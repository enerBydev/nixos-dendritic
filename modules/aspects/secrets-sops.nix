{ inputs, ... }:
{
  flake.modules.nixos.secrets-sops = {
    imports = [ inputs.sops-nix.nixosModules.sops ];

    sops = {
      age.keyFile = "/var/lib/sops-nix/key.txt";
      age.generateKey = false;
      validateSopsFiles = true;
    };
  };
}
