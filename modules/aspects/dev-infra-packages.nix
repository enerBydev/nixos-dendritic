_: {
  flake.modules.nixos.dev-infra-packages = { pkgs, ... }: {
    environment.systemPackages = with pkgs; [
      docker-compose
      distrobox
      qemu
      virt-viewer
    ];
  };
}
