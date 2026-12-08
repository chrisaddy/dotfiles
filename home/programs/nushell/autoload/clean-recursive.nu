# Delete every __pycache__, .venv and .databricks directory below the
# current directory. --exclude skips matches inside another match, so a
# __pycache__ inside a .venv is not removed twice.
def clean-recursive [
  --dry-run (-n)  # only list the directories
] {
  let names = "{__pycache__,.venv,.databricks}"
  let dirs = (
    glob $"**/($names)" --no-file --no-symlink --exclude [$"**/($names)/*/**"]
  )
  print $"($dirs | length) directories to delete"
  if $dry_run { return $dirs }
  $dirs | each {|dir| rm --recursive --permanent $dir; $dir }
}
