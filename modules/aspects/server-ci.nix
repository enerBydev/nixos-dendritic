_: {
  flake.modules.nixos.server-ci = { pkgs, ... }: {
    virtualisation.docker.enable = true;
    networking.firewall.checkReversePath = "loose";

    services.forgejo = {
      enable = true;
      lfs.enable = true;
      dump.enable = true;
      settings = {
        server = {
          DOMAIN = "energyserver";
          ROOT_URL = "http://energyserver:3000/";
          HTTP_PORT = 3000;
          SSH_DOMAIN = "energyserver";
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
        runner.labels = [
          "docker:docker://node:24-bookworm"
          "host:host"
        ];
      };
      secrets.server.connections.default.token_url = "/run/secrets/server/forgejo-runner-token";
      runtimes = {
        docker = true;
        host = true;
      };
      hostPackages = with pkgs; [
        nix
        git
        bash
        coreutils
        curl
        gawk
        gnused
        nodejs
        wget
      ];
    };
  };
}
