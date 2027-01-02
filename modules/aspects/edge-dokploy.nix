{
  config,
  ...
}:
# Bootstrap híbrido e imperativo de Dokploy v0.31.13 en enerbyservice:
# - El instalador oficial se fija por hash SHA-256 (pkgs.fetchurl), se ejecuta
#   como oneshot idempotente sólo si el servicio Swarm `dokploy` no existe y
#   se expone en /etc/dokploy-install.sh para actualizaciones manuales con el
#   mismo script verificado por Nix.
# - El bootstrap reintenta fallos transitorios (red/registro) con
#   Restart=on-failure y RestartSec=10s; StartLimitIntervalSec/StartLimitBurst
#   limitan los reintentos a 10 intentos en 5 minutos. Si el servicio ya existe,
#   el script sale 0 sin reinstalar y RemainAfterExit evita reinicios.
# - Requiere red en el primer arranque y confía en el script oficial de
#   terceros (riesgo de supply-chain mitigado por el hash pineado).
# - NixOS gestiona Docker, firewall y hardening; Dokploy gestiona sus
#   contenedores y Traefik de forma imperativa.
# - Actualizar Dokploy requiere revisar el nuevo instalador, su hash y las
#   notas de versión de Dokploy.
# dokploy-bootstrap y dokploy-firewall-guard se mantienen cohesionados en este
# aspecto porque el firewall protege el panel publicado por el bootstrap.
{
  flake.modules.nixos.edge-dokploy =
    { pkgs, ... }:
    let
      dokployInstaller = pkgs.fetchurl {
        url = "https://github.com/Dokploy/dokploy/releases/download/v0.31.13/install.sh";
        hash = "sha256-LhVwn32AmOdfMqUp+S3gQ1HwQisyNVYOXMejI6wUeq0=";
      };
      firewallGuardScript = ''
        if ! iptables -t raw -C PREROUTING -p tcp --dport 3000 ! -i tailscale0 ! -i lo -j DROP 2>/dev/null; then
          iptables -t raw -I PREROUTING -p tcp --dport 3000 ! -i tailscale0 ! -i lo -j DROP
        fi
        if ! ip6tables -t raw -C PREROUTING -p tcp --dport 3000 ! -i tailscale0 ! -i lo -j DROP 2>/dev/null; then
          ip6tables -t raw -I PREROUTING -p tcp --dport 3000 ! -i tailscale0 ! -i lo -j DROP
        fi
      '';
    in
    {
      imports = [ config.flake.modules.nixos.container-docker ];

      # Instalador oficial v0.31.13 verificado por Nix (fetchurl + hash SHA-256)
      # y accesible en /etc/dokploy-install.sh (symlink al store) para que las
      # actualizaciones manuales usen exactamente el mismo script auditable:
      #   sudo bash /etc/dokploy-install.sh update
      environment.etc."dokploy-install.sh".source = dokployInstaller;

      systemd.services = {
        dokploy-bootstrap = {
          description = "Bootstrap idempotente de Dokploy v0.31.13 (Docker Swarm + panel + Traefik)";
          wantedBy = [ "multi-user.target" ];
          wants = [ "network-online.target" ];
          after = [
            "docker.service"
            "network-online.target"
            "dokploy-firewall-guard.service"
          ];
          requires = [
            "docker.service"
            "dokploy-firewall-guard.service"
          ];
          path = with pkgs; [
            bash
            coreutils
            curl
            openssl
            iproute2
            gawk
            gnugrep
            gnused
            docker
            systemd
            procps
            findutils
            which
            hostname
          ];
          # Type=oneshot sólo admite Restart=on-failure (nunca on-success/always).
          # Si el primer arranque falla por red/Docker/registro, systemd reintenta
          # cada 10s; los límites permiten hasta 10 intentos en 5 minutos antes de
          # entrar en start-limit-hit. Con el servicio ya creado el script sale 0
          # y RemainAfterExit mantiene la unidad activa sin reinstalar.
          unitConfig = {
            StartLimitIntervalSec = 300;
            StartLimitBurst = 10;
          };
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            TimeoutStartSec = "15min";
            Restart = "on-failure";
            RestartSec = "10s";
          };
          script = ''
            set -eu
            if ${pkgs.docker}/bin/docker service inspect dokploy >/dev/null 2>&1; then
              echo "Dokploy ya está instalado; no se ejecuta el bootstrap."
              exit 0
            fi
            echo "Ejecutando instalador oficial Dokploy v0.31.13 (hash verificado)..."
            ${pkgs.bash}/bin/bash ${dokployInstaller}
          '';
        };

        # Docker publica el panel en 3000 con mode=host y puede saltarse el firewall
        # de NixOS; esta regla raw lo restringe a Tailscale y loopback. El guard
        # debe ejecutarse antes del bootstrap para que la regla exista antes de que
        # el instalador publique el panel. Para el setup inicial usar la IP de
        # Tailscale o un túnel SSH; tras configurar el dominio, deshabilitar el
        # puerto 3000 en Dokploy.
        dokploy-firewall-guard = {
          description = "Restringe el puerto 3000 de Dokploy a Tailscale/loopback";
          wantedBy = [ "multi-user.target" ];
          before = [ "dokploy-bootstrap.service" ];
          after = [
            "docker.service"
            "firewall.service"
          ];
          wants = [ "docker.service" ];
          path = [
            pkgs.iptables
            pkgs.iproute2
          ];
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
          };
          script = firewallGuardScript;
          reload = firewallGuardScript;
        };

        # NixOS recarga firewall.service (p. ej. en nixos-rebuild switch) sin vaciar
        # la tabla raw, pero propagamos la recarga al guard para reaplicar la regla
        # de forma idempotente.
        firewall.unitConfig.PropagatesReloadTo = [
          "dokploy-firewall-guard.service"
        ];
      };
    };
}
