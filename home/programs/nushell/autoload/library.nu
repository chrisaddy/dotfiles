# Pick a book under ~/books with fzf (newest first) and open it in leaf.
# The first directory is the category: `reading/book1.pdf` shows as
# `[reading] book1`, with the category in its own color.
def library [] {
  let root = ($nu.home-dir | path join books)
  let colors = { reading: green, unread: blue, finished: yellow }

  # One line per book: the label fzf shows, a tab, then the path it returns.
  let choice = (
    ls ($root | path join "**/*" | into glob)
    | where type == file
    | sort-by modified --reverse
    | each {|f|
        let rel = ($f.name | path relative-to $root)
        let parts = ($rel | path split)
        let stem = ($rel | path parse | get stem)
        let label = if ($parts | length) > 1 {
          let category = ($parts | first)
          let color = ($colors | get -o $category | default default)
          $"(ansi $color)[($category)](ansi reset) ($stem)"
        } else {
          $stem
        }
        $"($label)\t($rel)"
      }
    | to text
    | fzf --ansi --delimiter "\t" --with-nth 1
    | str trim
  )
  if ($choice | is-empty) { return }
  leaf open ($root | path join ($choice | split row "\t" | last))
}
