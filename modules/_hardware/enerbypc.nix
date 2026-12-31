# PLANTILLA de hardware para enerbypc.
# Reemplazar al provisionar con:
#   nixos-generate-config --show-hardware-config > modules/_hardware/enerbypc.nix
# Este archivo público es genérico a propósito: no contiene UUIDs reales.
#
# Esquema previsto: Btrfs (subvolúmenes @, @home, @nix) + swap en partición
# LUKS para hibernación. Ver ./common-btrfs.nix para los valores por defecto
# y la alternativa de swapfile Btrfs.
#
# GPU y VA-API: la plantilla NO fija driver; al provisionar detecta la GPU con
#   lspci -k | grep -A3 -E 'VGA|3D'
# y activa sólo el bloque que corresponda (ver docs/public/operations.md).
# Mientras no se active nada, NixOS usa modesetting/fbdev + Mesa de
# hardware.graphics.enable (básico para AMD/Intel; NVIDIA necesita driver
# propietario). Si un bloque usa `pkgs`, cambia la cabecera a `{ pkgs, ... }:`
# conservando `imports`. No dejes bloques de fabricantes distintos activos.
#
# NVIDIA propietario (requiere unfree; `base` ya habilita allowUnfree):
#   services.xserver.videoDrivers = [ "nvidia" ];
#   hardware.nvidia.open = true; # obligatorio con drivers >=560; true Turing+, false clásico
#   # hardware.nvidia.modesetting.enable ya es true por defecto con drivers >=535.
#   # hardware.nvidia.videoAcceleration (true por defecto) ya añade
#   # pkgs.nvidia-vaapi-driver; si se desactiva, añadirlo a extraPackages:
#   # hardware.graphics.extraPackages = [ pkgs.nvidia-vaapi-driver ];
#
# AMD (Mesa/RADV ya cubre OpenGL/Vulkan; añade libva/VDPAU si hace falta):
#   hardware.graphics.extraPackages = with pkgs; [
#     libva
#     libva-vdpau-driver
#     libvdpau-va-gl
#   ];
#
# Intel (Broadwell+ con intel-media-driver; GPUs antiguas: intel-vaapi-driver):
#   hardware.graphics.extraPackages = with pkgs; [
#     intel-media-driver
#     libva
#     libva-utils # proporciona vainfo
#   ];
#
# Verificación tras rebuild: `nvidia-smi` (NVIDIA), `vainfo` (VA-API),
# `vulkaninfo`/`glxinfo` (Vulkan/OpenGL) y probar Steam / GeForceNOW.
{ ... }:
{
  imports = [ ./common-btrfs.nix ];
}
