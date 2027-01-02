{
  config,
  ...
}:
let
  dockerModule = config.flake.modules.nixos.container-docker;
in
{
  flake.modules.nixos.server-ci = { config, ... }: {
    imports = [ dockerModule ];

    # Expone la CLI del servicio en `/run/current-system/sw/bin/forgejo` para
    # operar el bootstrap del admin como `forgejo` (ver
    # docs/public/operations.md); el módulo de Forgejo no la añade al PATH.
    environment.systemPackages = [ config.services.forgejo.package ];

    services.forgejo = {
      enable = true;
      lfs.enable = true;
      dump.enable = true;
      settings = {
        server = {
          DOMAIN = "enerbyserver";
          ROOT_URL = "http://enerbyserver:3000/";
          HTTP_PORT = 3000;
          SSH_DOMAIN = "enerbyserver";
          DISABLE_SSH = true;
          LFS_START_SERVER = true;
        };
        service = {
          DISABLE_REGISTRATION = true;
        };
        repository = {
          DEFAULT_BRANCH = "dev";
        };
        actions = {
          ENABLED = true;
        };
      };
    };

    services.forgejo-runner.instances.default = {
      enable = true;
      settings = {
        server.connections.default = {
          url = "http://127.0.0.1:3000";
          # Placeholder: sustituir por el UUID real al registrar el runner en Forgejo.
          uuid = "00000000-0000-0000-0000-000000000000";
        };
        # `host:host` es root-equivalente (acceso directo al host y al daemon
        # Docker) y queda deshabilitado por defecto. Si algún día se necesita,
        # habilitarlo sólo con un runner/VM/usuario dedicado aislado.
        runner.labels = [
          "docker:docker://node:24-bookworm"
        ];
      };
      # El módulo NixOS de forgejo-runner transforma cada ruta de `secrets`
      # en `LoadCredential=<ruta-con-__>:<archivo>` y la sustituye en la
      # configuración; el servicio es DynamicUser, así que el secreto
      # root:root 0400 lo abre systemd (root), no el runner directamente.
      secrets.server.connections.default.token_url = "/run/secrets/server/forgejo-runner-token";
      runtimes = {
        docker = true;
        host = false;
      };
    };

    # Forgejo queda accesible sólo por `tailscale0` (trusted, cifrado con
    # WireGuard) y loopback; no se abre el puerto 3000 en la interfaz LAN
    # (`dendritic.lanInterface`) para evitar HTTP plano en la red local.
    # `ROOT_URL` usa el nombre MagicDNS/IP tailnet (http://enerbyserver:3000/).
  };
}
