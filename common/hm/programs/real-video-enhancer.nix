{ lib, pkgs, ... }:

let
  pname = "real-video-enhancer";
  version = "2.4.1";

  src = pkgs.fetchzip {
    url = "https://github.com/TNTwise/REAL-Video-Enhancer/releases/download/RVE-${version}/REAL-Video-Enhancer-${version}-Linux-portable_x86_64.zip";
    hash = "sha256:nhv3pzVQ0ba0lwokENJ+Ldl1EDK8Cc2WS+yW0KP2FR8=";
  };

  realBin = "${src}/REAL-Video-Enhancer";

  libPath = lib.makeLibraryPath [
    pkgs.glib
    pkgs.dbus
    pkgs.libxkbcommon
    pkgs.libxkbcommon.out
    pkgs.xorg.libX11
    pkgs.xorg.libXrandr
    pkgs.xorg.libXcursor
    pkgs.xorg.libXfixes
    pkgs.xorg.xcbutilimage
    pkgs.xorg.xcbutilkeysyms
    pkgs.xorg.xcbutilrenderutil
    pkgs.xorg.xcbutilwm
    pkgs.xorg.xcbutilcursor
    pkgs.libGL
    pkgs.mesa
    # libvulkan.so.1 for the NCNN (Vulkan) backend; NixOS does not place the
    # Vulkan loader in /run/opengl-driver/lib, so the ncnn wrappers otherwise
    # fail to import and the backend is never detected.
    pkgs.vulkan-loader
    pkgs.fontconfig
    pkgs.freetype
    pkgs.libxcb
    pkgs.libxext
    pkgs.libxrender
    pkgs.libdrm
    pkgs.zlib
    pkgs.zstd
    pkgs.stdenv.cc.cc.lib
  ];

  # Preinstalled inference backends for the Python interpreter that RVE keeps
  # under ~/.local/share/REAL-Video-Enhancer. The app normally pip-installs
  # these at runtime: the TensorRT install fails on NixOS because NVIDIA's
  # PyPI stubs download the real wheels from pypi.nvidia.com through the
  # portable Python, which cannot verify the SSL chain, and the NCNN wrappers
  # cannot resolve libvulkan.so.1 (see libPath above). The launcher exposes
  # this fixed package set to that interpreter through PYTHONPATH, so no
  # runtime downloads or writes to the user's home directory are needed.
  # Versions mirror RVE 2.4.1's own pins (src/DownloadDeps.py); the
  # torch-tensorrt wheel matches the torch 2.9.0+cu130 build installed by the
  # app's Download tab.
  rveBackendWheels = [
    (pkgs.fetchurl {
      # Metapackage sdist; built offline inside rveBackends below.
      name = "tensorrt-10.12.0.36.tar.gz";
      url = "https://files.pythonhosted.org/packages/2c/ad/c7cc31ec45eb2d28444f99a30f8477d6bb16ec230107a6e8bec16125890d/tensorrt-10.12.0.36.tar.gz";
      hash = "sha256-skaoMMJnE+CXtzFRkX4QHPuBqg5ydMPDtMH5+LiGvi4=";
    })
    (pkgs.fetchurl {
      name = "tensorrt_cu12-10.12.0.36.tar.gz";
      url = "https://files.pythonhosted.org/packages/a2/5f/be05d7a6683e06333a3ba195e5d68dc602294eb21d4bbbe8c01941bb614b/tensorrt_cu12-10.12.0.36.tar.gz";
      hash = "sha256-rt7uAZXAQlkqxrBTaxm8jNuxpUjzXgnST7544cdiF8U=";
    })
    (pkgs.fetchurl {
      name = "tensorrt_cu12_bindings-10.12.0.36-cp312-none-manylinux_2_28_x86_64.whl";
      url = "https://files.pythonhosted.org/packages/df/40/d6d0599e1b3ac79a3583f03eec951a4c4c91c1a600bcc779e29a3012b359/tensorrt_cu12_bindings-10.12.0.36-cp312-none-manylinux_2_28_x86_64.whl";
      hash = "sha256-+zos6Wx0cqRrvuIDDOalT9ajLe2kAcHGfZ3gV1UOAXE=";
    })
    (pkgs.fetchurl {
      # Real TensorRT libraries (~3.1 GB); PyPI only ships a stub that
      # downloads this file at build time with a broken SSL context.
      name = "tensorrt_cu12_libs-10.12.0.36-py2.py3-none-manylinux_2_28_x86_64.whl";
      url = "https://pypi.nvidia.com/tensorrt-cu12-libs/tensorrt_cu12_libs-10.12.0.36-py2.py3-none-manylinux_2_28_x86_64.whl";
      hash = "sha256-ORADnh1J3g7f3Ivyc+QK1LhanVfHw4P+DiL3VBfflhA=";
    })
    (pkgs.fetchurl {
      name = "torch_tensorrt-2.9.0+cu130-cp312-cp312-manylinux_2_28_x86_64.whl";
      url = "https://download.pytorch.org/whl/cu130/torch_tensorrt-2.9.0%2Bcu130-cp312-cp312-manylinux_2_28_x86_64.whl";
      hash = "sha256-Vxd/E9FBc9p1p6mjk2DQMazPxsz8ydYwmg9YdvIH+ZU=";
    })
    (pkgs.fetchurl {
      name = "dllist-2.0.0-py3-none-any.whl";
      url = "https://files.pythonhosted.org/packages/7b/07/a212ca4cfe56fa35c8315307e37df218e5946c726a792b5c7a795b245c10/dllist-2.0.0-py3-none-any.whl";
      hash = "sha256-zTB7GpG8RvrghPjIF9eb5+NJUbFJov1pAEdy4DVzv7M=";
    })
    (pkgs.fetchurl {
      name = "ncnn-1.0.20250916-cp312-cp312-manylinux_2_24_x86_64.manylinux_2_28_x86_64.whl";
      url = "https://files.pythonhosted.org/packages/04/72/29cfbe1347196ffe1c3f7bbab4426626bf8046af1ad2dffc9d479c29f406/ncnn-1.0.20250916-cp312-cp312-manylinux_2_24_x86_64.manylinux_2_28_x86_64.whl";
      hash = "sha256-nVksRwQZW4wS854RmYTuf+0hblHeD9cTKsMTayHxOXM=";
    })
    (pkgs.fetchurl {
      name = "rife_ncnn_vulkan_python_tntwise-1.4.5-cp312-cp312-manylinux1_x86_64.whl";
      url = "https://files.pythonhosted.org/packages/93/5d/b7cfcbb0f08e07d76a083727e2b03e743e29aa078f90a8c2d026b49e1b89/rife_ncnn_vulkan_python_tntwise-1.4.5-cp312-cp312-manylinux1_x86_64.whl";
      hash = "sha256-YIBtyW3ueSFEjLKMn9o1lno/GJI/huXMQQUPrqI+Oy8=";
    })
    (pkgs.fetchurl {
      name = "upscale_ncnn_py-1.2.0-cp312-none-manylinux1_x86_64.whl";
      url = "https://files.pythonhosted.org/packages/e0/3b/44ebc02f1e659ab9ec388db46e31f4776cdf9bf90c0d5e8729289dd5403f/upscale_ncnn_py-1.2.0-cp312-none-manylinux1_x86_64.whl";
      hash = "sha256-+KaxYauo1BTjoL0Pjpy6kQRbs+XegG9RffTSXiYn61g=";
    })
    (pkgs.fetchurl {
      name = "nvidia_cuda_runtime_cu12-12.9.79-py3-none-manylinux2014_x86_64.manylinux_2_17_x86_64.whl";
      url = "https://files.pythonhosted.org/packages/bc/46/a92db19b8309581092a3add7e6fceb4c301a3fd233969856a8cbf042cd3c/nvidia_cuda_runtime_cu12-12.9.79-py3-none-manylinux2014_x86_64.manylinux_2_17_x86_64.whl";
      hash = "sha256-Jbui37AdSKm1nKR0oaxDxuv3AR8bC4zET1TrasSKlsM=";
    })
  ];

  backendPython = pkgs.python312.withPackages (ps: [
    ps.pip
    ps.setuptools
    ps.wheel
  ]);

  rveBackends = pkgs.runCommand "rve-backends-${version}" {
    nativeBuildInputs = [ backendPython ];
  } ''
    export HOME="$TMPDIR"
    # Store paths carry a "<hash>-" prefix that pip rejects as part of a
    # wheel filename, so give every file its plain name first.
    mkdir wheels
    for w in ${lib.concatStringsSep " " rveBackendWheels}; do
      f="''${w##*/}"
      cp "$w" "wheels/''${f#*-}"
    done
    cd wheels
    python3 -m pip install --no-index --no-deps --no-build-isolation \
      --no-cache-dir --no-warn-script-location --target "$out" \
      tensorrt-10.12.0.36.tar.gz \
      tensorrt_cu12-10.12.0.36.tar.gz \
      tensorrt_cu12_bindings-*.whl \
      tensorrt_cu12_libs-*.whl \
      torch_tensorrt-*.whl \
      dllist-*.whl \
      ncnn-*.whl \
      rife_ncnn_vulkan_python_tntwise-*.whl \
      upscale_ncnn_py-*.whl \
      nvidia_cuda_runtime_cu12-*.whl
    # The Linux TensorRT wheel also ships a 1.79 GB Windows binary; loading it
    # can only fail, so drop it to save store space.
    rm -f "$out"/tensorrt_libs/libnvinfer_builder_resource_win.so.*
  '';

  launcher = pkgs.writeShellScriptBin "real-video-enhancer" ''
    # /run/opengl-driver/lib provides libcuda.so.1 so the PyTorch backend can
    # initialize CUDA; the backend inherits this environment from the frontend.
    export LD_LIBRARY_PATH="${src}/lib:${libPath}:/run/opengl-driver/lib:$LD_LIBRARY_PATH"
    # Preinstalled TensorRT/NCNN backend packages for the Python interpreter
    # that RVE manages under ~/.local/share/REAL-Video-Enhancer.
    export PYTHONPATH="${rveBackends}''${PYTHONPATH:+:$PYTHONPATH}"
    export QT_QPA_PLATFORM=xcb
    exec "${realBin}" "$@"
  '';

  icon = pkgs.fetchurl {
    url = "https://raw.githubusercontent.com/TNTwise/REAL-Video-Enhancer/2.0/icons/logo-v2.svg";
    hash = "sha256:076i4qgzjps62r4q91jza11xr8w5ws0nq9v5km056fk6la97yjzq";
  };
in
{
  home.packages = [ launcher ];

  xdg.desktopEntries.real-video-enhancer = {
    name = "REAL Video Enhancer";
    comment = "AI-powered video upscaling and enhancement";
    exec = "${launcher}/bin/real-video-enhancer %F";
    icon = icon;
    terminal = false;
    type = "Application";
    categories = [
      "Video"
      "Graphics"
      "Utility"
    ];
    mimeType = [ "video/x-matroska" ];
    startupNotify = true;
  };
}