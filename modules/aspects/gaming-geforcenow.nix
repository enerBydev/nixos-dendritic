{ inputs, ... }:
{
  flake.modules.nixos.gaming-geforcenow = {
    imports = [ inputs.nix-flatpak.nixosModules.nix-flatpak ];

    # Flatpak requiere XDG Desktop Portals; COSMIC ya lo habilita, se declara
    # aquí para que el aspecto sea autocontenido.
    xdg.portal.enable = true;

    services.flatpak = {
      enable = true;
      remotes = [
        {
          name = "flathub";
          location = "https://dl.flathub.org/repo/flathub.flatpakrepo";
        }
        {
          # NVIDIA distribuye el cliente oficial de GeForce NOW como Flatpak
          # desde su propio repositorio (no está en nixpkgs).
          name = "GeForceNOW";
          location = "https://international.download.nvidia.com/GFNLinux/flatpak/geforcenow.flatpakrepo";
        }
      ];
      packages = [
        {
          appId = "com.nvidia.geforcenow";
          origin = "GeForceNOW";
        }
      ];
      update.auto = {
        enable = true;
        onCalendar = "weekly";
      };
    };
  };
}
