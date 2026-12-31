{ lib, ... }:
# Política de firewall de Tailscale (UDP 41641, puerto WireGuard):
# - `openFirewall = true` abre sólo UDP 41641 para conexiones directas
#   entrantes; no abre puertos de servicios.
# - El default es `false`: work/server/service prefieren mínimo ataque y
#   funcionan por DERP/relay o agujereado saliente. Cada host puede habilitar
#   conexiones directas con `services.tailscale.openFirewall = true;`
#   (enerbydev lo hace en su hostModule).
{
  flake.modules.nixos.tailscale = {
    services.tailscale = {
      enable = true;
      openFirewall = lib.mkDefault false;
    };
    networking.firewall.trustedInterfaces = [ "tailscale0" ];
  };
}
