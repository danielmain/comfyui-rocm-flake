{ pkgs
, lib
, comfyui-rocm
, writeText
, dockerTools
}:

let
  # Generate docker-compose.yml content declaratively
  composeConfig = {
    version = "3.8";
    services = {
      comfyui = {
        image = "${comfyui-rocm.docker.imageName}:${comfyui-rocm.docker.imageTag}";
        container_name = "comfyui-rocm";

        environment = [
          "HSA_OVERRIDE_GFX_VERSION=11.0.0"
          "HIP_VISIBLE_DEVICES=0"
        ];

        network_mode = "host";

        devices = [
          "/dev/kfd"
          "/dev/dri"
        ];

        group_add = [ "video" ];

        ipc = "host";

        cap_add = [ "SYS_PTRACE" ];

        security_opt = [ "seccomp=unconfined" ];

        volumes = [
          "./:/pwd"
          "./data/models:/comfyui/models"
          "./data/output:/comfyui/output"
        ];

        stdin_open = true;
        tty = true;
        restart = "unless-stopped";
      };
    };
  };

  # Convert Nix attrset to YAML
  composeYaml = pkgs.runCommand "docker-compose.yml" {
    buildInputs = [ pkgs.yq-go ];
    preferLocalBuild = true;
  } ''
    echo '${builtins.toJSON composeConfig}' | yq eval -P '.' > $out
  '';

  # Wrapper script that manages the Docker Compose setup
  dockerComposeWrapper = pkgs.writeShellScriptBin "comfyui-docker-compose" ''
    set -euo pipefail

    WORK_DIR="''${1:-$(pwd)/comfyui-workspace}"

    # Create workspace directory structure
    mkdir -p "$WORK_DIR"/{data/{models,output},logs}
    cd "$WORK_DIR"

    # Copy the generated docker-compose.yml
    cp ${composeYaml} docker-compose.yml

    # Ensure Docker image is loaded
    if ! docker image inspect ${comfyui-rocm.docker.imageName}:${comfyui-rocm.docker.imageTag} >/dev/null 2>&1; then
      echo "Loading ComfyUI Docker image..."
      docker load < ${comfyui-rocm.docker}
    fi

    # Execute docker-compose command
    case "''${2:-up}" in
      "up")
        echo "Starting ComfyUI..."
        exec ${pkgs.docker-compose}/bin/docker-compose up -d
        ;;
      "down")
        echo "Stopping ComfyUI..."
        exec ${pkgs.docker-compose}/bin/docker-compose down
        ;;
      "logs")
        exec ${pkgs.docker-compose}/bin/docker-compose logs -f
        ;;
      "restart")
        ${pkgs.docker-compose}/bin/docker-compose down
        exec ${pkgs.docker-compose}/bin/docker-compose up -d
        ;;
      "shell")
        exec ${pkgs.docker-compose}/bin/docker-compose exec comfyui /bin/bash
        ;;
      *)
        echo "Usage: $0 [workspace-dir] {up|down|logs|restart|shell}"
        echo "  workspace-dir: Directory for ComfyUI data (default: ./comfyui-workspace)"
        echo ""
        echo "Commands:"
        echo "  up       - Start ComfyUI container"
        echo "  down     - Stop ComfyUI container"
        echo "  logs     - Show container logs"
        echo "  restart  - Restart ComfyUI container"
        echo "  shell    - Open shell in container"
        exit 1
        ;;
    esac
  '';

  # Alternative: Pure Nix docker-compose implementation
  nixDockerCompose = pkgs.writeShellScriptBin "comfyui-nix-compose" ''
    set -euo pipefail

    WORK_DIR="''${1:-$(pwd)/comfyui-workspace}"
    ACTION="''${2:-up}"

    mkdir -p "$WORK_DIR"/{data/{models,output},logs}

    case "$ACTION" in
      "up")
        echo "Starting ComfyUI with pure Nix approach..."
        ${pkgs.docker}/bin/docker run -d \
          --name comfyui-rocm-nix \
          --restart unless-stopped \
          --network host \
          --device /dev/kfd \
          --device /dev/dri \
          --group-add video \
          --ipc host \
          --cap-add SYS_PTRACE \
          --security-opt seccomp=unconfined \
          -v "$WORK_DIR:/pwd" \
          -v "$WORK_DIR/data/models:/comfyui/models" \
          -v "$WORK_DIR/data/output:/comfyui/output" \
          -e HSA_OVERRIDE_GFX_VERSION=11.0.0 \
          -e HIP_VISIBLE_DEVICES=0 \
          ${comfyui-rocm.docker.imageName}:${comfyui-rocm.docker.imageTag}
        ;;
      "down")
        ${pkgs.docker}/bin/docker stop comfyui-rocm-nix || true
        ${pkgs.docker}/bin/docker rm comfyui-rocm-nix || true
        ;;
      "logs")
        exec ${pkgs.docker}/bin/docker logs -f comfyui-rocm-nix
        ;;
      *)
        echo "Usage: $0 [workspace-dir] {up|down|logs}"
        ;;
    esac
  '';

in pkgs.symlinkJoin {
  name = "comfyui-docker-compose";
  paths = [ dockerComposeWrapper nixDockerCompose ];

  passthru = {
    config = composeConfig;
    yaml = composeYaml;
    wrapper = dockerComposeWrapper;
    nixCompose = nixDockerCompose;
  };
}
