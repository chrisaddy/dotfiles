# The io hosts as Nix remote builders and binary cache, for the other NixOS
# machines (hosts/common/io-client.nix) and for the io hosts themselves
# (hosts/io/common.nix). Plain data, read with `import`.
#
# To add a builder: once the host is installed and on the tailnet, add its
# host key below, from
#   ssh-keyscan -t ed25519 <host>.tail27c5.ts.net
# A host that is not listed here is never used as a builder.
#
# The cache runs on io1 (harmonia), and stays off until its signing key
# exists. To turn it on, on io1:
#   sudo mkdir -p /var/lib/secrets
#   sudo nix key generate-secret --key-name io1-cache-1 | sudo tee /var/lib/secrets/harmonia.secret >/dev/null
#   sudo chmod 600 /var/lib/secrets/harmonia.secret
#   sudo nix key convert-secret-to-public < /var/lib/secrets/harmonia.secret
#   sudo systemctl restart harmonia.socket
# then put the printed public key in cache.publicKey and switch the clients.
{
  tailnet = "tail27c5.ts.net";

  hostKeys = {
    io1 = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAII9L8ix+HUSI+q0yZnbQwwDCNFJnkdwFcf2Y+EjZrTwS";
  };

  # Keys allowed to send builds, as the restricted `nix-ssh` user (it can
  # only talk to the Nix daemon, no shell). The private halves stay in
  # /root/.ssh on each client: the Nix daemon, which runs as root, logs in.
  clientKeys = [
    # thunk: /root/.ssh/nix-builder
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAvz9JNKYqNCcip3ju0UirXgkt4zqxUjniHUomzDH0Mo nix-builder@thunk"
  ];

  # Builds a host takes at once. CPU-only boxes with 16 GB each; raise it
  # if `nproc` on the hosts allows.
  maxJobs = 4;

  cache = {
    host = "io1";
    port = 5000;
    # null until the key is generated (see above).
    publicKey = null;
  };
}
