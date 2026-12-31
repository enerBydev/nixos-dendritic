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
