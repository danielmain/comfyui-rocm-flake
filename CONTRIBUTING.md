# Contributing to ComfyUI ROCm Flake

## Development Setup

```bash
git clone https://github.com/danielmain/comfyui-rocm-flake.git
cd comfyui-rocm-flake
nix develop
```

## Testing

Before submitting a PR, please test:

1. Native build: `nix build`
2. Docker build: `nix build .#docker`
3. NixOS module: Test in VM or actual system
4. Different GPU configurations

## Submitting Changes

1. Fork the repository
2. Create a feature branch
3. Make your changes
4. Test thoroughly
5. Submit a pull request

## Code Style

- Follow Nix coding conventions
- Use functional programming principles
- Add proper documentation
- Include tests where applicable
