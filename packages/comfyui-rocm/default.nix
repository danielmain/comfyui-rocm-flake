{ pkgs
, lib
, fetchFromGitHub
, python3Packages
, supportsROCm ? true
, rocmPackages
, writeShellScriptBin
}:

let
  python = python3Packages.python;

  # Use Nix's Python packages instead of pip during build
  pythonEnv = python.withPackages (ps: with ps; [
    # Core Python packages available in nixpkgs
    pillow
    numpy
    pyyaml
    requests
    tqdm
    psutil
    safetensors
    # Note: We'll handle PyTorch via runtime installation or use the Docker approach
  ]);

  # Simple wrapper script that manages ComfyUI via Docker
  # This avoids the complex Python dependency issues
  comfyui-docker-manager = writeShellScriptBin "comfyui-rocm" ''
    set -euo pipefail

    # Get the directory where this script is located
    SCRIPT_DIR="$(cd "$(dirname "''${BASH_SOURCE[0]}")" && pwd)"

    # Try to find the flake directory
    FLAKE_DIR="$PWD"
    if [ -f "flake.nix" ]; then
      FLAKE_DIR="$PWD"
    elif [ -f "../flake.nix" ]; then
      FLAKE_DIR="$(cd .. && pwd)"
    elif [ -f "../../flake.nix" ]; then
      FLAKE_DIR="$(cd ../.. && pwd)"
    else
      echo "Error: Could not find flake.nix. Please run from the comfyui-rocm-flake directory."
      exit 1
    fi

    COMPOSE_FILE="$FLAKE_DIR/examples/docker-compose.yml"
    DOCKERFILE="$FLAKE_DIR/packages/comfyui-rocm/Dockerfile"

    if [ ! -f "$COMPOSE_FILE" ]; then
      echo "Error: docker-compose.yml not found at $COMPOSE_FILE"
      exit 1
    fi

    cd "$FLAKE_DIR/examples"

    case "''${1:-help}" in
      "build")
        echo "Building ComfyUI ROCm Docker image..."
        if [ ! -f "$DOCKERFILE" ]; then
          echo "Error: Dockerfile not found at $DOCKERFILE"
          exit 1
        fi
        docker build -t comfyui-rocm -f "$DOCKERFILE" "$(dirname "$DOCKERFILE")"
        echo "✅ Docker image 'comfyui-rocm' built successfully"
        ;;
      "up"|"start")
        echo "Starting ComfyUI..."
        # Create data directories
        mkdir -p data/models data/output
        docker-compose up -d
        echo "✅ ComfyUI started! Access it at: http://localhost:8188"
        echo "📁 Models directory: $(pwd)/data/models/"
        echo "📁 Output directory: $(pwd)/data/output/"
        ;;
      "down"|"stop")
        echo "Stopping ComfyUI..."
        docker-compose down
        echo "✅ ComfyUI stopped"
        ;;
      "logs")
        echo "Showing ComfyUI logs (Ctrl+C to exit):"
        docker-compose logs -f comfyui
        ;;
      "shell")
        echo "Opening shell in ComfyUI container..."
        docker-compose exec comfyui /bin/bash
        ;;
      "status")
        echo "ComfyUI Status:"
        docker-compose ps
        ;;
      "restart")
        echo "Restarting ComfyUI..."
        docker-compose restart comfyui
        echo "✅ ComfyUI restarted"
        ;;
      "help"|*)
        echo "🎨 ComfyUI ROCm Docker Manager"
        echo ""
        echo "Usage: comfyui-rocm <command>"
        echo ""
        echo "Commands:"
        echo "  build    - Build the ComfyUI Docker image"
        echo "  start    - Start ComfyUI container (creates data dirs)"
        echo "  stop     - Stop ComfyUI container"
        echo "  restart  - Restart ComfyUI container"
        echo "  logs     - Show container logs (follow mode)"
        echo "  shell    - Open bash shell in container"
        echo "  status   - Show container status"
        echo "  help     - Show this help message"
        echo ""
        echo "🌐 Web interface: http://localhost:8188"
        echo "📁 Models: ./data/models/ (shared with container)"
        echo "📁 Output: ./data/output/ (shared with container)"
        echo ""
        echo "First-time setup:"
        echo "  1. comfyui-rocm build    # Build the Docker image"
        echo "  2. comfyui-rocm start    # Start the service"
        echo "  3. Open http://localhost:8188 in your browser"
        ;;
    esac
  '';

  # System info script
  rocm-info = writeShellScriptBin "comfyui-rocm-info" ''
    echo "🔍 ComfyUI ROCm System Information"
    echo ""

    echo "📊 System:"
    echo "  OS: $(uname -o)"
    echo "  Kernel: $(uname -r)"
    echo "  Arch: $(uname -m)"
    echo ""

    ${lib.optionalString supportsROCm ''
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

in pkgs.symlinkJoin {
  name = "comfyui-rocm";
  paths = [ comfyui-docker-manager rocm-info ];

  passthru = {
    version = "0.1.0";
    description = "ComfyUI ROCm Docker management wrapper";
  };
}
