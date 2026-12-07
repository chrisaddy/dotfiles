# Pick a book under ~/books with fzf (newest first) and open it in leaf.
def library [] {
  let root = ($nu.home-dir | path join books)
  let choice = (
    ls ($root | path join "**/*" | into glob)
    | where type == file
    | sort-by modified --reverse
    | get name
    | each { path relative-to $root }
    | to text
    | fzf
    | str trim
  )
  if ($choice | is-empty) { return }
  leaf open ($root | path join $choice)
}
