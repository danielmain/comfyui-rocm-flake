{
  description = "ComfyUI with AMD ROCm support - Nix Flake";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs = { self, nixpkgs, flake-utils }:
    flake-utils.lib.eachDefaultSystem (system:
      let
        pkgs = import nixpkgs {
          inherit system;
          config = {
            allowUnfree = true;
            allowUnfreePredicate = pkg: builtins.elem (nixpkgs.lib.getName pkg) [
              "triton"
              "cudatoolkit"
              "cudnn"
              "libnvjitlink"
              "libcublas"
              "libcufft"
              "libcurand"
              "libcusolver"
              "libcusparse"
              "nccl"
              "tensorrt"
            ];
          };
        };

        supportsROCm = builtins.elem system [ "x86_64-linux" "aarch64-linux" ];

        comfyui-rocm-pkg = pkgs.callPackage ./packages/comfyui-rocm {
          inherit supportsROCm;
        };

        # Extract the individual tools from the symlinkJoin
        comfyui-manager = pkgs.writeShellScriptBin "comfyui-rocm" (builtins.readFile (pkgs.callPackage ./packages/comfyui-rocm { inherit supportsROCm; } + "/bin/comfyui-rocm"));

        rocm-info = pkgs.writeShellScriptBin "comfyui-rocm-info" ''
          echo "🔍 ComfyUI ROCm System Information"
          echo ""

          echo "📊 System:"
          echo "  OS: $(uname -o)"
          echo "  Kernel: $(uname -r)"
          echo "  Arch: $(uname -m)"
          echo ""

          ${pkgs.lib.optionalString supportsROCm ''
            echo "🎮 ROCm Status:"
            if command -v rocminfo >/dev/null 2>&1; then
              echo "  ROCm available: ✅"
              rocminfo | grep -E "(Agent|Marketing Name)" | head -5 || true
            else
              echo "  ROCm available: ❌ (rocminfo not found)"
            fi
            echo ""

            echo "🖥️  GPU Devices:"
            if [ -e /dev/kfd ]; then
              echo "  /dev/kfd: ✅ $(ls -la /dev/kfd)"
            else
              echo "  /dev/kfd: ❌ (not found)"
            fi

            if [ -d /dev/dri ]; then
              echo "  /dev/dri: ✅"
              ls -la /dev/dri/ 2>/dev/null | grep -E "(card|render)" || echo "    No GPU cards found"
            else
              echo "  /dev/dri: ❌ (not found)"
            fi
            echo ""
          ''}

          echo "🐳 Docker Status:"
          if command -v docker >/dev/null 2>&1; then
            echo "  Docker available: ✅"
            if docker ps >/dev/null 2>&1; then
              echo "  Docker daemon: ✅ Running"
              echo "  ComfyUI containers:"
              docker ps --filter name=comfyui --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}" || echo "    No ComfyUI containers found"
            else
              echo "  Docker daemon: ❌ Not running or no permission"
            fi
          else
            echo "  Docker available: ❌"
          fi
        '';

      in {
        packages = {
          default = comfyui-rocm-pkg;
          comfyui-rocm = comfyui-rocm-pkg;
          rocm-info = rocm-info;
        };

        devShells.default = pkgs.mkShell {
          buildInputs = with pkgs; [
            docker
            docker-compose
            python3
            python3Packages.pip
            python3Packages.virtualenv
          ] ++ pkgs.lib.optionals supportsROCm [
            rocmPackages.rocm-smi
            rocmPackages.rocminfo
            rocmPackages.clr
            rocmPackages.rocm-runtime
            rocmPackages.rocblas
            rocmPackages.hipblas
          ];

          shellHook = ''
            echo "ComfyUI ROCm Development Environment"
            echo "Note: Unfree packages (PyTorch, etc.) are automatically allowed"
            echo ""
            echo "Available commands:"
            echo "  nix run .#comfyui-rocm      # ComfyUI management"
            echo "  nix run .#rocm-info         # System information"
            echo "  comfyui-rocm build && comfyui-rocm start  # Quick setup"
            ${pkgs.lib.optionalString supportsROCm ''
              echo ""
              echo "ROCm Status:"
              rocminfo | head -20 || echo "ROCm not properly configured"
            ''}
          '';
        };

        apps = {
          default = flake-utils.lib.mkApp {
            drv = comfyui-rocm-pkg;
            exePath = "/bin/comfyui-rocm";
          };

          comfyui = flake-utils.lib.mkApp {
            drv = comfyui-rocm-pkg;
            exePath = "/bin/comfyui-rocm";
          };

          # Add rocm-info as a separate app
          rocm-info = flake-utils.lib.mkApp {
            drv = rocm-info;
            exePath = "/bin/comfyui-rocm-info";
          };

          info = flake-utils.lib.mkApp {
            drv = rocm-info;
            exePath = "/bin/comfyui-rocm-info";
          };
        };
      }
    ) // {
      nixosModules = {
        default = import ./nixos-module.nix;
        comfyui-rocm = import ./nixos-module.nix;
      };

      templates = {
        default = {
          path = ./examples;
          description = "ComfyUI ROCm setup template";
        };
      };
    };
}
