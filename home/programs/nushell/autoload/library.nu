# Pick a book under ~/books with skim and open it in leaf.
# Book files are named `title [author].ext` inside a category directory,
# for example `reading/Crafting Interpreters [Robert Nystrom].epub`. skim
# shows one row per book with the category, title and author in columns,
# and the search matches all three.
#
# Keys in skim:
#   enter   open the book in leaf
#   ctrl-r  rename the book (title and author), then go back to skim
#   alt-m   move the book to another category, then go back to skim
#           (not ctrl-m: a terminal sends ctrl-m and enter as the same byte)
#
# `sk` comes from nu_plugin_skim (programs.nushell.plugins in nushell.nix).
def library [] {
  let root = ($nu.home-dir | path join books)
  # nu_plugin_skim 0.32 returns only the selected item, not the key that
  # accepted it (its --expect is disabled). So each action key first creates
  # its own flag file and then accepts; the file that exists tells which key
  # it was. `execute`, not `execute-silent`: the silent one does not wait,
  # so skim can exit before the file exists.
  let base = (mktemp --tmpdir library-action.XXXXXX)
  rm $base
  let actions = { rename: $"($base).rename", move: $"($base).move" }
  let bind = {
    ctrl-r: $"execute\(touch '($actions.rename)'\)+accept"
    alt-m: $"execute\(touch '($actions.move)'\)+accept"
  }
  loop {
    let books = (library-books $root)
    if ($books | is-empty) { return }
    let book = (
      library-rows $books
      | sk --format {get row} --prompt "title or author> " --bind $bind
    )
    let action = ($actions | transpose name file | where {|a| $a.file | path exists } | get -o 0.name)
    $actions | values | where { path exists } | each { rm $in }
    if ($book | is-empty) { return }
    match $action {
      rename => { library-rename $book }
      move => { library-move $root $book }
      _ => { leaf open $book.path; return }
    }
  }
}

# All books under $root as records, in the order skim shows them.
def library-books [root: path] {
  # skim's default layout puts the first item at the bottom, next to the
  # prompt. So this order shows reading at the bottom, then unread, then
  # finished. Books with no category or another category go on top.
  let order = [reading unread finished]
  ls ($root | path join "**/*" | into glob)
  | where type == file
  | sort-by modified
  | each {|f|
      let rel = ($f.name | path relative-to $root)
      let parts = ($rel | path split)
      let stem = ($rel | path parse | get stem)
      # `title [author]`; a name without `[author]` is all title.
      let parsed = ($stem | parse --regex '^(?<title>.*?)\s*\[(?<author>[^\]]*)\]$')
      let category = if ($parts | length) > 1 { $parts | first } else { "" }
      {
        rank: ($order | enumerate | where item == $category | get -o 0.index | default ($order | length))
        category: $category
        title: (if ($parsed | is-empty) { $stem } else { $parsed.0.title })
        author: (if ($parsed | is-empty) { "" } else { $parsed.0.author })
        path: $f.name
      }
    }
  # sort-by is stable, so each category keeps the modified order above.
  | sort-by rank
}

# Add the `row` that skim shows: category, title and author in columns.
def library-rows [books: list] {
  let colors = { reading: green, unread: blue, finished: yellow }
  let max_title = 60
  let short = {|t| if ($t | str length) > $max_title { ($t | str substring 0..($max_title - 2)) + "…" } else { $t } }
  # Pad on the plain text, then color, so the ANSI codes do not move columns.
  let cat_w = ($books | each { $"[($in.category)]" | str length } | math max)
  let title_w = ($books | each { do $short $in.title | str length } | math max)
  $books | each {|b|
    let tag = if $b.category == "" { "" } else { $"[($b.category)]" }
    let color = ($colors | get -o $b.category | default default)
    let cat_col = $"(ansi $color)($tag | fill -w $cat_w)(ansi reset)"
    let author_col = $"(ansi dark_gray)($b.author)(ansi reset)"
    $b | insert row $"($cat_col)  (do $short $b.title | fill -w $title_w)  ($author_col)"
  }
}

# Ask for a new title and author, then rename the file in its directory.
# Enter at a prompt keeps the current value; `-` clears the author.
def library-rename [book: record] {
  print $"(ansi cyan)Rename(ansi reset) ($book.path | path basename)"
  print $"(ansi dark_gray)Enter keeps the current value. `-` clears the author.(ansi reset)"
  let title = (input --default $book.title "title:  " | str trim)
  let author_in = (input --default $book.author "author: " | str trim)
  let author = if $author_in == "-" { "" } else { $author_in }

  if ($title | is-empty) or ($title + $author | str contains "/") {
    print $"(ansi red)Not renamed: the title is empty or a name contains `/`.(ansi reset)"
    input "Press Enter to go back."
    return
  }
  let ext = ($book.path | path parse | get extension)
  let stem = if ($author | is-empty) { $title } else { $"($title) [($author)]" }
  let target = ($book.path | path dirname | path join $"($stem).($ext)")
  if $target == $book.path { return }
  if ($target | path exists) {
    print $"(ansi red)Not renamed: ($target | path basename) exists.(ansi reset)"
    input "Press Enter to go back."
    return
  }
  mv $book.path $target
}

# Ask for a category with skim, then move the book into that directory.
def library-move [root: path, book: record] {
  let colors = { reading: green, unread: blue, finished: yellow }
  let target_category = (
    [reading unread finished]
    | where $it != $book.category
    | each {|c| { name: $c, row: $"(ansi ($colors | get $c))[($c)](ansi reset)" } }
    | sk --format {get row} --prompt $"move ($book.title) to> "
  )
  if ($target_category | is-empty) { return }
  let dir = ($root | path join $target_category.name)
  let target = ($dir | path join ($book.path | path basename))
  if ($target | path exists) {
    print $"(ansi red)Not moved: ($target | path relative-to $root) exists.(ansi reset)"
    input "Press Enter to go back."
    return
  }
  mkdir $dir
  mv $book.path $target
}
