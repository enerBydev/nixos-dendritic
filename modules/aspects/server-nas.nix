{ config, ... }:
# Precondición: requiere el aspecto `user-enerby`, que crea el usuario
# config.dendritic.userName con UID 1000. Samba usa ese usuario y los
# tmpfiles crean `/srv/nas` con su ownership; NFS fija `anonuid=1000` y
# `anongid=100` (all_squash), así que si cambia el UID/GID hay que
# parametrizar esos valores en `services.nfs.server.exports`.
let
  inherit (config.dendritic) userName lanInterface lanSubnet;
in
{
  flake.modules.nixos.server-nas = { pkgs, ... }: {
    systemd.tmpfiles.rules = [
      "d /srv/nas 0775 ${userName} users -"
      "d /srv/nas/shared 0775 ${userName} users -"
    ];

    services.samba = {
      enable = true;
      openFirewall = false;
      settings = {
        global = {
          workgroup = "WORKGROUP";
          "server string" = "enerbyserver NAS";
          "map to guest" = "Never";
          "server min protocol" = "SMB2_10";
          "smb encrypt" = "desired";
        };
        nas = {
          path = "/srv/nas";
          browseable = "yes";
          "read only" = "no";
          "valid users" = userName;
          "create mask" = "0664";
          "directory mask" = "0775";
        };
      };
    };

    services.nfs.server = {
      enable = true;
      mountdPort = 20048;
      lockdPort = 32769;
      statdPort = 32765;
      exports = {
        "/srv/nas" = {
          # Subred LAN parametrizada en `dendritic.lanSubnet` (placeholder
          # seguro "192.168.1.0/24" hasta fijar la LAN real al provisionar).
          "${lanSubnet}" = [
            "rw"
            "sync"
            "no_subtree_check"
            "all_squash"
            "anonuid=1000"
            "anongid=100"
          ];
        };
      };
    };

    environment.systemPackages = with pkgs; [
      restic
      borgbackup
    ];

    # Puertos NAS sólo en la interfaz LAN configurada (`dendritic.lanInterface`)
    # y Tailscale (trusted).
    networking.firewall.interfaces.${lanInterface} = {
      allowedTCPPorts = [
        139
        445
        111
        2049
        20048
        32765
        32769
      ];
      allowedUDPPorts = [
        137
        138
        111
        2049
        20048
        32765
        32769
      ];
    };
  };
}
