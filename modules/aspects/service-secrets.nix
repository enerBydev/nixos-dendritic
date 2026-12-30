_: {
  flake.modules.nixos.service-secrets = {
    sops.defaultSopsFile = ../../secrets/service/example.yaml;
    # Secreto de ejemplo cifrado para validar sops-nix en enerbyservice; reemplazar/rotar.
    sops.secrets."service/example" = {
      key = "example";
    };
  };
}
