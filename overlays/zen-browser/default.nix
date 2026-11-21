{
  lib,
  stdenv,
  fetchurl,
  patchelf,
  wrapGAppsHook3,
  xdg-utils,
  libGL,
  libGLU,
  libevent,
  libffi,
  libjpeg,
  libpng,
  libstartup_notification,
  libvpx,
  libwebp,
  fontconfig,
  libxkbcommon,
  zlib,
  freetype,
  gtk3,
  libxml2,
  dbus,
  xcb-util-cursor,
  alsa-lib,
  libpulseaudio,
  pango,
  atk,
  cairo,
  gdk-pixbuf,
  glib,
  gsettings-desktop-schemas,
  adwaita-icon-theme,
  udev,
  libva,
  mesa,
  libnotify,
  cups,
  pciutils,
  ffmpeg,
  libglvnd,
  pipewire,
  xorg,
}:

let
  pname = "zen-browser";
  version = "1.24.1b";

  suffix =
    {
      aarch64-linux = "aarch64";
      x86_64-linux = "x86_64";
    }
    .${stdenv.hostPlatform.system} or (throw "Unsupported system: ${stdenv.hostPlatform.system}");

  src = fetchurl {
    url = "https://github.com/zen-browser/desktop/releases/download/${version}/zen.linux-${suffix}.tar.xz";
    sha256 = "sha256-xZKjH+j6pd3+kdYkO1DDEH4YMcEkdTn+A8wE8P1cuc0=";
  };

  runtimeLibs = [
    libGL
    libGLU
    libevent
    libffi
    libjpeg
    libpng
    libstartup_notification
    libvpx
    libwebp
    stdenv.cc.cc
    fontconfig
    libxkbcommon
    zlib
    freetype
    gtk3
    libxml2
    dbus
    xcb-util-cursor
    alsa-lib
    libpulseaudio
    pango
    atk
    cairo
    gdk-pixbuf
    glib
    udev
    libva
    mesa
    libnotify
    cups
    pciutils
    ffmpeg
    libglvnd
    pipewire
  ]
  ++ (with xorg; [
    libxcb
    libX11
    libXcursor
    libXrandr
    libXi
    libXext
    libXcomposite
    libXdamage
    libXfixes
    libXScrnSaver
  ]);
in
stdenv.mkDerivation {
  inherit pname version src;

  dontConfigure = true;
  dontBuild = true;
  dontPatchELF = true;
  dontStrip = true;

  nativeBuildInputs = [
    patchelf
    wrapGAppsHook3
  ];

  buildInputs = [
    glib
    gsettings-desktop-schemas
    gtk3
    adwaita-icon-theme
  ];

  installPhase = ''
    runHook preInstall

    mkdir -p $out/lib $out/bin
    # stdenv unpackPhase cd's into the tarball's top-level dir; it IS the
    # bundle (zen binary, zen-bin, libxul.so, browser/, …)
    cp -r . $out/lib/zen

    ln -s $out/lib/zen/zen $out/bin/zen

    install -Dm644 ${./zen.desktop} $out/share/applications/zen.desktop
    install -Dm644 $out/lib/zen/browser/chrome/icons/default/default128.png \
      $out/share/icons/hicolor/128x128/apps/zen.png

    runHook postInstall
  '';

  preFixup = ''
    interpreter="$(cat $NIX_CC/nix-support/dynamic-linker)"
    for binary in zen zen-bin updater glxtest vaapitest gfxtest pingsender; do
      if [ -f "$out/lib/zen/$binary" ]; then
        patchelf --set-interpreter "$interpreter" "$out/lib/zen/$binary"
      fi
    done

    gappsWrapperArgs+=(
      --prefix LD_LIBRARY_PATH : "${lib.makeLibraryPath runtimeLibs}:$out/lib/zen"
      --prefix PATH : ${lib.makeBinPath [ xdg-utils ]}
      --set MOZ_LEGACY_PROFILES 1
      --set MOZ_ALLOW_DOWNGRADE 1
      --set MOZ_APP_LAUNCHER zen
    )
  '';

  meta = {
    homepage = "https://zen-browser.app";
    description = "Privacy-focused Firefox-based browser with a customizable UI";
    license = lib.licenses.mpl20;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    maintainers = [ ];
    platforms = [
      "x86_64-linux"
      "aarch64-linux"
    ];
    mainProgram = "zen";
  };
}
