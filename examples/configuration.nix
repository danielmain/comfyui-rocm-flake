# Example NixOS configuration using ComfyUI ROCm flake
{ config, pkgs, ... }:

{
  # Import the ComfyUI ROCm module
  imports = [
    # Add this flake as an input and reference its module
  ];

  # Enable ComfyUI service
  services.comfyui-rocm = {
    enable = true;
    host = "0.0.0.0";  # Allow network access
    port = 8188;
    openFirewall = true;
    useDocker = false;  # Use native approach
  };

  # Ensure AMD GPU support
  hardware.graphics = {
    enable = true;
    extraPackages = with pkgs; [
      rocmPackages.clr.icd
      rocmPackages.rocm-runtime
    ];
  };

  # Example user configuration
  users.users.daniel = {
    isNormalUser = true;
    extraGroups = [ "video" "render" "docker" ];
  };
}
