# Pick a book under ~/books with skim and open it in leaf.
# The first directory is the category: `reading/book1.pdf` shows as
# `[reading] book1`, with the category in its own color.
# `sk` comes from nu_plugin_skim (programs.nushell.plugins in nushell.nix).
def library [] {
  let root = ($nu.home-dir | path join books)
  let colors = { reading: green, unread: blue, finished: yellow }
  # skim's default layout puts the first item at the bottom, next to the
  # prompt. So this order shows reading at the bottom, then unread, then
  # finished. Books with no category or another category go on top.
  let order = [reading unread finished]

  let choice = (
    ls ($root | path join "**/*" | into glob)
    | where type == file
    | sort-by modified
    | each {|f|
        let rel = ($f.name | path relative-to $root)
        let parts = ($rel | path split)
        let stem = ($rel | path parse | get stem)
        let category = if ($parts | length) > 1 { $parts | first } else { null }
        let label = if $category == null {
          $stem
        } else {
          let color = ($colors | get -o $category | default default)
          $"(ansi $color)[($category)](ansi reset) ($stem)"
        }
        let rank = ($order | enumerate | where item == $category | get -o 0.index | default ($order | length))
        { rank: $rank, label: $label, path: $f.name }
      }
    # sort-by is stable, so each category keeps the modified order above.
    | sort-by rank
    | sk --format {get label}
  )
  if ($choice | is-empty) { return }
  leaf open $choice.path
}
