_: {
  flake.modules.nixos.container-docker = {
    virtualisation.docker.enable = true;
    # Docker manipula reglas de firewall/NAT; estos hosts requieren reverse-path laxo.
    networking.firewall.checkReversePath = "loose";
  };
}
