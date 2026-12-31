_: {
  flake.modules.nixos.firewall-ssh-lan = {
    # Abre explícitamente SSH (22) en la interfaz por defecto de LAN.
    # `services.openssh.openFirewall = false` es deliberado: este aspecto se
    # limita a los puestos pc/dev; el servidor declara SSH en la interfaz
    # configurada por `dendritic.lanInterface` desde su host y el edge lo abre
    # en `hardening-edge`.
    networking.firewall.allowedTCPPorts = [ 22 ];
  };
}
