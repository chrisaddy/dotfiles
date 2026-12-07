# Pick a book under ~/books with skim and open it in leaf.
# Book files are named `title [author].ext` inside a category directory,
# for example `reading/Crafting Interpreters [Robert Nystrom].epub`. skim
# shows one row per book with the category, title and author in columns,
# and the search matches all three.
# `sk` comes from nu_plugin_skim (programs.nushell.plugins in nushell.nix).
def library [] {
  let root = ($nu.home-dir | path join books)
  let colors = { reading: green, unread: blue, finished: yellow }
  # skim's default layout puts the first item at the bottom, next to the
  # prompt. So this order shows reading at the bottom, then unread, then
  # finished. Books with no category or another category go on top.
  let order = [reading unread finished]
  let max_title = 60

  let books = (
    ls ($root | path join "**/*" | into glob)
    | where type == file
    | sort-by modified
    | each {|f|
        let rel = ($f.name | path relative-to $root)
        let parts = ($rel | path split)
        let stem = ($rel | path parse | get stem)
        # `title [author]`; a name without `[author]` is all title.
        let parsed = ($stem | parse --regex '^(?<title>.*?)\s*\[(?<author>[^\]]*)\]$')
        let title = if ($parsed | is-empty) { $stem } else { $parsed.0.title }
        let author = if ($parsed | is-empty) { "" } else { $parsed.0.author }
        let category = if ($parts | length) > 1 { $parts | first } else { "" }
        {
          rank: ($order | enumerate | where item == $category | get -o 0.index | default ($order | length))
          category: $category
          title: (if ($title | str length) > $max_title { ($title | str substring 0..($max_title - 2)) + "…" } else { $title })
          author: $author
          path: $f.name
        }
      }
    # sort-by is stable, so each category keeps the modified order above.
    | sort-by rank
  )
  if ($books | is-empty) { return }

  # Pad on the plain text, then color, so the ANSI codes do not move columns.
  let cat_w = ($books | each { $"[($in.category)]" | str length } | math max)
  let title_w = ($books | get title | str length | math max)
  let choice = (
    $books
    | each {|b|
        let tag = if $b.category == "" { "" } else { $"[($b.category)]" }
        let color = ($colors | get -o $b.category | default default)
        let cat_col = $"(ansi $color)($tag | fill -w $cat_w)(ansi reset)"
        let author_col = $"(ansi dark_gray)($b.author)(ansi reset)"
        $b | insert row $"($cat_col)  ($b.title | fill -w $title_w)  ($author_col)"
      }
    | sk --format {get row} --prompt "title or author> "
  )
  if ($choice | is-empty) { return }
  leaf open $choice.path
}
