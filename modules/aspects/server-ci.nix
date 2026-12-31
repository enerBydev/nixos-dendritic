{
  config,
  ...
}:
let
  inherit (config.dendritic) lanInterface;
in
{
  flake.modules.nixos.server-ci = { ... }: {
    imports = [ config.flake.modules.nixos.container-docker ];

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
      secrets.server.connections.default.token_url = "/run/secrets/server/forgejo-runner-token";
      runtimes = {
        docker = true;
        host = false;
      };
    };

    # Forgejo accesible sólo en la interfaz LAN configurada
    # (`dendritic.lanInterface`) y Tailscale (trusted).
    networking.firewall.interfaces.${lanInterface}.allowedTCPPorts = [ 3000 ];
  };
}
