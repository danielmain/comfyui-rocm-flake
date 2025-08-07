## ⚠️ Important: Unfree Packages

This flake **automatically allows unfree packages** (PyTorch, CUDA libraries, etc.) that are required for AI/ML functionality.

### What This Means:

- ✅ **Users don't need to set `NIXPKGS_ALLOW_UNFREE=1`**
- ✅ **Works out of the box**: `nix run github:danielmain/comfyui-rocm-flake`
- ⚖️ **License consideration**: Some dependencies have unfree licenses (MIT, proprietary)

### If You Prefer to Control Unfree Packages:

```bash
# Option 1: Use environment variable (overrides flake settings)
NIXPKGS_ALLOW_UNFREE=0 nix build .#comfyui-rocm --impure

# Option 2: Fork and modify the flake.nix to remove allowUnfree = true
```

### Affected Packages:

- **triton** - PyTorch JIT compiler (unfreeRedistributable + MIT)
- **CUDA libraries** - NVIDIA proprietary libraries
- **Various PyTorch dependencies** - Mixed licenses

---
