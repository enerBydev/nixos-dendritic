{ lib, ... }:
# `options.dendritic` pertenece al sistema de módulos de flake-parts (nivel
# flake), no a NixOS: se consume por closure desde los aspectos y hosts y no
# es configurable por host dentro de `nixosSystem` (`specialArgs` no se usa).
{
  options.dendritic = {
    userName = lib.mkOption {
      type = lib.types.str;
      default = "enerby";
      description = "Único usuario interactivo del proyecto, compartido por todos los hosts.";
    };

    lanInterface = lib.mkOption {
      type = lib.types.str;
      default = "lan0";
      description = ''
        Interfaz LAN de `enerbyserver`, usada por el host y los aspectos
        `server-*` para abrir sus puertos en
        `networking.firewall.interfaces.<lanInterface>`. `"lan0"` es un
        placeholder lógico para que las plantillas públicas evalúen sin
        hardware real; al provisionar debe sustituirse por el nombre real de
        la NIC (p. ej. `enp1s0`). Esta opción no crea ni renombra la interfaz:
        el nombre debe coincidir con el que asigna el kernel/udev.
      '';
    };

    lanSubnet = lib.mkOption {
      type = lib.types.str;
      default = "192.168.1.0/24";
      description = ''
        Subred LAN real del homelab en notación CIDR, usada como clave del
        export NFS de `/srv/nas` en `server-nas`. `"192.168.1.0/24"` es un
        placeholder seguro (subred /24 típica, no toda la RFC1918) para que
        la plantilla pública evalúe sin datos reales; al provisionar debe
        ajustarse a la subred LAN real (p. ej. `"10.20.30.0/24"`) o
        sobreescribirse en `modules/hosts/enerbyserver.nix`.
      '';
    };

    userDescription = lib.mkOption {
      type = lib.types.str;
      default = "enerby";
      description = "Descripción GECOS del usuario interactivo.";
    };

    sshAuthorizedKeys = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [
        "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGRwndEdRRcV8IFhMGGFaU/mbRH2QHTdgdZKqdJY9yFO enerby@nixos-dendritic"
      ];
      description = ''
        Claves públicas SSH del usuario. No incluir claves privadas; la clave
        privada correspondiente se guarda fuera del repo (~/.ssh/id_ed25519).
      '';
    };

    hosts = lib.mkOption {
      type = lib.types.attrsOf lib.types.deferredModule;
      default = { };
      description = "Configuraciones NixOS del nivel superior, indexadas por nombre de host.";
    };
  };
}
