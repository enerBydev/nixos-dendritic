{ lib, ... }:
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
      default = [ ];
      description = ''
        Claves públicas SSH del usuario. No incluir claves privadas; se pueden
        añadir aquí o mantener en ~/.ssh/authorized_keys fuera del repo.
      '';
    };

    hosts = lib.mkOption {
      type = lib.types.attrsOf lib.types.deferredModule;
      default = { };
      description = "Configuraciones NixOS del nivel superior, indexadas por nombre de host.";
    };
  };
}
