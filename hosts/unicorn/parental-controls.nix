# Parental controls for willa on unicorn. The numbers to change are in
# `limits` below; a switch applies them.
#
# - Login hours: PAM (pam_time) refuses willa's logins outside the window,
#   at the greeter and on the text consoles.
# - Screen time: Timekpr-nExT gives a daily allowance inside the same
#   window and logs her out when it runs out. A notification counts down
#   first. While she is logged in, `sudo timekpra --getuserinfo willa`
#   shows the time left; `sudo timekpra --settimeleft willa + 1800` gives
#   her 30 more minutes today.
# - DNS: every lookup goes to CleanBrowsing's Family filter, which blocks
#   adult sites, proxies and VPNs, and forces SafeSearch on Google, Bing and
#   DuckDuckGo and Restricted Mode on YouTube. The Wi-Fi network's DNS is
#   ignored, and willa's own programs cannot reach another DNS server.
# - Firefox: opens only the sites in `allowedSites` (YouTube Kids for now),
#   which is also its start page. No private windows, no DNS over HTTPS
#   (which would skip the filter), no proxy, no about:config, and no
#   add-ons except uBlock Origin.
#
# Not covered: willa can run any program Nix can fetch (`nix run`, which
# the dev role needs), including another browser that does DNS over HTTPS.
# Tailscale's "Override local DNS" setting in the admin console, if turned
# on, would also send her lookups past the filter.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  user = "willa";

  limits = {
    # Logins and screen time only between these hours (24 h clock), every day.
    from = 7;
    until = 20;
    # Daily screen-time allowance, Monday to Sunday.
    daily = [
      "2h"
      "2h"
      "2h"
      "2h"
      "2h"
      "3h"
      "3h"
    ];
  };

  # The only sites Firefox opens, as match patterns (scheme://host/path,
  # `*.` for subdomains). Everything else shows Firefox's "blocked" page.
  # This filters pages and frames only: the video and image servers a site
  # loads from need no entry.
  allowedSites = [
    # YouTube Kids. Its home page is Firefox's start page (below).
    "https://youtubekids.com/*"
    "https://*.youtubekids.com/*"
    # Google sign-in, for the parent setup of YouTube Kids profiles.
    "https://accounts.google.com/*"
    "https://accounts.youtube.com/*"
    # Her own files and local dev servers, for the dev role.
    "file:///*"
    "http://localhost/*"
    "http://127.0.0.1/*"
  ];

  pad = n: lib.fixedWidthString 2 "0" (toString n);

  timekpr = config.services.timekpr.package;

  # CleanBrowsing Family, with the name for DNS over TLS.
  familyDns = [
    "185.228.168.168#family-filter-dns.cleanbrowsing.org"
    "185.228.169.168#family-filter-dns.cleanbrowsing.org"
    "2a0d:2a00:1::#family-filter-dns.cleanbrowsing.org"
    "2a0d:2a00:2::#family-filter-dns.cleanbrowsing.org"
  ];
in
{
  # ── Login hours ──────────────────────────────────────────────────────────
  environment.etc."security/time.conf".text = ''
    # services;ttys;users;times
    *;*;${user};Al${pad limits.from}00-${pad limits.until}00
  '';

  # greetd's account stack is `include login`, so this covers the greeter
  # and the text consoles. First in the stack, before any `sufficient`
  # module could skip it.
  security.pam.services.login.rules.account.time = {
    control = "required";
    modulePath = "${pkgs.pam}/lib/security/pam_time.so";
    args = [ "conffile=/etc/security/time.conf" ];
    order = 10000;
  };

  # ── Screen time ──────────────────────────────────────────────────────────
  services.timekpr = {
    enable = true;
    adminUsers = [ "hyperprior" ];
  };

  # Upstream tracks only x11, wayland and mir sessions. ratspace runs on the
  # VT and greetd's sessions may register as tty, so track tty too (a text
  # console login would otherwise be free time). hyperprior is never tracked.
  environment.etc."timekpr".source = lib.mkForce (
    pkgs.runCommand "timekpr-etc" { } ''
      cp -r ${timekpr}/etc/timekpr $out
      chmod -R u+w $out
      substituteInPlace $out/timekpr.conf \
        --replace-fail "TIMEKPR_SESSION_TYPES_CTRL = x11;wayland;mir" \
                       "TIMEKPR_SESSION_TYPES_CTRL = x11;wayland;mir;tty" \
        --replace-fail "TIMEKPR_SESSION_TYPES_EXCL = tty;unspecified" \
                       "TIMEKPR_SESSION_TYPES_EXCL = unspecified" \
        --replace-fail "TIMEKPR_USERS_EXCL = " \
                       "TIMEKPR_USERS_EXCL = hyperprior;"
    ''
  );

  # timekpr keeps per-user limits in its own state, set through timekpra.
  # This writes them from `limits` at boot and after every switch that
  # changes them.
  systemd.services."timekpr-limits-${user}" = {
    description = "Screen-time limits for ${user}";
    after = [ "timekpr.service" ];
    requires = [ "timekpr.service" ];
    wantedBy = [ "multi-user.target" ];
    path = [ timekpr ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    script = ''
      # timekprd takes a moment to appear on the system bus.
      for _ in $(seq 30); do
        timekpra --getuserinfo ${user} >/dev/null 2>&1 && break
        sleep 1
      done
      timekpra --setalloweddays ${user} '1;2;3;4;5;6;7'
      timekpra --setallowedhours ${user} ALL '${
        lib.concatMapStringsSep ";" toString (lib.range limits.from (limits.until - 1))
      }'
      timekpra --settimelimits ${user} '${lib.concatStringsSep ";" limits.daily}'
      timekpra --settrackinactive ${user} false
      timekpra --setlockouttype ${user} terminate
    '';
  };

  # The tray client shows the time left and sends the warnings; ratspace and
  # Hyprland do not run XDG autostart entries, so start it from systemd.
  home-manager.users.${user} = {
    systemd.user.services.timekpr-client = {
      Unit = {
        Description = "Timekpr-nExT client";
        PartOf = [ "graphical-session.target" ];
        After = [ "graphical-session.target" ];
      };
      Service = {
        ExecStart = "${timekpr}/bin/timekprc";
        Restart = "on-failure";
      };
      Install.WantedBy = [ "graphical-session.target" ];
    };
    # Shows timekpr's countdown before a logout.
    services.mako.enable = true;
  };

  # ── DNS ──────────────────────────────────────────────────────────────────
  services.resolved = {
    enable = true;
    settings.Resolve = {
      DNS = familyDns;
      # Without this, resolved falls back to its built-in servers.
      FallbackDNS = familyDns;
      Domains = [ "~." ];
      DNSOverTLS = "opportunistic";
    };
  };

  # NetworkManager neither writes resolv.conf nor hands the network's DNS
  # servers to resolved, so only the servers above are ever used.
  networking.networkmanager.dns = lib.mkForce "none";
  networking.networkmanager.settings.main.systemd-resolved = false;

  # willa's programs may only look names up through resolved (127.0.0.53 or
  # nss-resolve): plain DNS and DNS over TLS to any other server are
  # rejected. resolved itself runs as its own user and is unaffected.
  networking.firewall.extraCommands = ''
    ip46tables -D OUTPUT -j parental-dns 2>/dev/null || true
    ip46tables -F parental-dns 2>/dev/null || true
    ip46tables -X parental-dns 2>/dev/null || true
    ip46tables -N parental-dns
    ip46tables -A parental-dns -o lo -j RETURN
    for proto in tcp udp; do
      for port in 53 853; do
        ip46tables -A parental-dns -m owner --uid-owner ${user} -p "$proto" --dport "$port" -j REJECT
      done
    done
    ip46tables -A OUTPUT -j parental-dns
  '';
  networking.firewall.extraStopCommands = ''
    ip46tables -D OUTPUT -j parental-dns 2>/dev/null || true
    ip46tables -F parental-dns 2>/dev/null || true
    ip46tables -X parental-dns 2>/dev/null || true
  '';

  # ── Firefox ──────────────────────────────────────────────────────────────
  # The policies are system-wide, so the allowlist also applies to
  # hyperprior's Firefox on this machine.
  programs.firefox.policies = {
    WebsiteFilter = {
      Block = [ "<all_urls>" ];
      Exceptions = allowedSites;
    };
    Homepage = {
      URL = "https://www.youtubekids.com/";
      StartPage = "homepage";
      Locked = true;
    };
    # New tabs are blank rather than showing links she cannot open.
    NewTabPage = false;
    DisablePrivateBrowsing = true;
    DNSOverHTTPS = {
      Enabled = false;
      Locked = true;
    };
    Proxy = {
      Mode = "none";
      Locked = true;
    };
    BlockAboutConfig = true;
    BlockAboutProfiles = true;
    ExtensionSettings = {
      "*".installation_mode = "blocked";
      "uBlock0@raymondhill.net" = {
        installation_mode = "force_installed";
        install_url = "https://addons.mozilla.org/firefox/downloads/latest/ublock-origin/latest.xpi";
      };
    };
  };
}
