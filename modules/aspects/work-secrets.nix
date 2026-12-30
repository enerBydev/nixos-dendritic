_: {
  flake.modules.nixos.work-secrets = {
    sops.defaultSopsFile = ../../secrets/work/example.yaml;
    # Secreto de ejemplo cifrado para validar sops-nix en enerbywork; reemplazar/rotar.
    sops.secrets."work/example" = {
      key = "example";
    };
  };
}
