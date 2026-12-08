# Tern (stencil.so/tern) learns a pane's directory from OSC 7 and starts new
# blocks there. Its bash/zsh/fish integration sends a WSL directory the way
# Windows names it (file:////wsl.localhost/<distro>/home/..., and /mnt/c/x as
# file:///C:/x), but its nushell integration sends file://<host>/home/...,
# which Tern turns into \home\... -- a path Windows can't open -- so new
# blocks fall back to the Windows home folder (/mnt/c/Users/...).
#
# This re-sends the directory in the Windows form after Tern's own report.
# Tern's integration appends its hook to pre_prompt after our files run, so
# the first hook below moves the reporter to the end of the list once; from
# the second prompt on it runs last. It does nothing outside WSL or outside
# Tern (the integration sets $env.__tern).

if ($env.WSL_DISTRO_NAME? | is-not-empty) {
  $env.__tern_wsl_cwd = {||
    if ($env.__tern? | is-empty) { return }
    let safe = {|p| $p | url encode | str replace -a "%2D" "-" | str replace -a "%5F" "_" | str replace -a "%7E" "~" }
    let pwd = $env.PWD
    let m = ($pwd | parse -r '^/mnt/(?<drive>[a-zA-Z])(?<rest>/.*)?$')
    let path = if ($m | is-not-empty) {
      let rest = ($m.0.rest | default "" | if ($in | is-empty) { "/" } else { $in })
      $"/($m.0.drive | str uppercase):(do $safe $rest)"
    } else {
      $"//wsl.localhost/(do $safe $"($env.WSL_DISTRO_NAME)($pwd)")"
    }
    print -n $"\e]7;file://($path)\a"
  }

  $env.config.hooks.pre_prompt = (
    $env.config.hooks.pre_prompt?
    | default []
    | prepend {||
        let hooks = $env.config.hooks.pre_prompt
        if ($hooks | last) != $env.__tern_wsl_cwd {
          $env.config.hooks.pre_prompt = ($hooks | where {|h| $h != $env.__tern_wsl_cwd } | append $env.__tern_wsl_cwd)
        }
      }
    | append $env.__tern_wsl_cwd
  )
}
