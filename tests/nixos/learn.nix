# The practice machine of the Nix course, in a container: the same configuration as the
# course VMs of d3vs3c00ps/nix-lab. `task nixos:learn` starts it, and the tests of the
# course lessons run in it.
{ lib, nixLab, ... }:
{
  imports = [
    (import "${nixLab}/modules/course" {
      hostName = "course-01";
      # What container.nix does, so that the machine still works after a rebuild.
      lab = ''

        imports = [ "''${modulesPath}/virtualisation/docker-image.nix" ];
        boot.loader.systemd-boot.enable = lib.mkForce false;
        networking.resolvconf.enable = false;
        systemd.services."getty@tty1".enable = false;
        systemd.services."autovt@tty1".enable = false;
        documentation.enable = false;
        networking.firewall.enable = lib.mkForce true;
        environment.stub-ld.enable = lib.mkForce true;
      '';
    })
  ];

  # The container profile writes its own configuration.nix: replace it.
  systemd.services.course-init.unitConfig.ConditionPathExists = lib.mkForce "!/etc/nixos/lab.nix";

  # Without Docker's mounts: a rollback to the first system would stop "/", then D-Bus.
  systemd.services.course-init.script = lib.mkAfter "nixos-generate-config --no-filesystems";

  # base.nix turns flakes on for the other tests. Here the reader does it, in a lesson.
  nix.settings.experimental-features = lib.mkForce [ ];
}
