{
  description = "Build GNOME Shell 50.0 from the official GNOME release tarball";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs =
    {
      self,
      nixpkgs,
      flake-utils,
    }:
    let
      overlay = final: prev:
        let
          replaceInputs =
            oldInputs: removals: additions:
            (prev.lib.subtractLists removals oldInputs) ++ additions;
        in
        {
          gsettings-desktop-schemas = prev.gsettings-desktop-schemas.overrideAttrs (oldAttrs: rec {
            version = "50.0";

            src = prev.fetchurl {
              url = "mirror://gnome/sources/gsettings-desktop-schemas/50/gsettings-desktop-schemas-${version}.tar.xz";
              hash = "sha256-NY8HyyU3J2UOEygF3zxp97+QRIBAvOFxtvbyyxucN+8=";
            };
          });

          gjs = prev.gjs.overrideAttrs (oldAttrs: rec {
            version = "1.88.0";

            src = prev.fetchurl {
              url = "mirror://gnome/sources/gjs/1.88/gjs-${version}.tar.xz";
              hash = "sha256-MKC58zF+jmCxiW2ykDxw6LDNM9+VPDKHVYA6dRkdxFM=";
            };

            patches =
              builtins.filter (
                patch:
                !builtins.elem (builtins.baseNameOf (toString patch)) [
                  "fix-paths.patch"
                  "installed-tests-path.patch"
                  "disable-introspection-test.patch"
                ]
              ) oldAttrs.patches
              ++ [
                ./gjs-fix-paths-1.88.patch
                ./gjs-installed-tests-path-1.88.patch
                ./gjs-installed-tests-prefix-1.88.patch
                ./gjs-disable-introspection-test-1.88.patch
              ];
          });

          pipewire = prev.pipewire.overrideAttrs (oldAttrs: rec {
            version = "1.6.0";

            src = prev.fetchFromGitLab {
              domain = "gitlab.freedesktop.org";
              owner = "pipewire";
              repo = "pipewire";
              rev = version;
              hash = "sha256-Xc5ouBvT8v0hA3lPfCjhCicoem0jk4knevj7LJJipJ4=";
            };

            mesonFlags =
              builtins.filter (flag: flag != "-Dsystemd=enabled") oldAttrs.mesonFlags
              ++ [
                "-Dlibsystemd=enabled"
                "-Dbluez5-codec-ldac-dec=disabled"
                "-Dbluez5-plc-spandsp=disabled"
                "-Donnxruntime=disabled"
              ];

            meta = oldAttrs.meta // {
              changelog = "https://gitlab.freedesktop.org/pipewire/pipewire/-/releases/${version}";
            };
          });

          libinput = prev.libinput.overrideAttrs (oldAttrs: rec {
            version = "1.30.0";

            src = prev.fetchurl {
              url = "https://gitlab.freedesktop.org/libinput/libinput/-/archive/${version}/libinput-${version}.tar.gz";
              hash = "sha256-/M5wF0a49e5XxnJOljSW0iI6ljmFbG0bgRz/OObdRGU=";
            };

            patches =
              builtins.filter
                (patch: builtins.baseNameOf (toString patch) != "udev-absolute-path.patch")
                (oldAttrs.patches or [ ]);

            buildInputs = (oldAttrs.buildInputs or [ ]) ++ [ prev.lua5_4 ];
          });

          libadwaita = prev.libadwaita.overrideAttrs (oldAttrs: {
            # Bust nixbuild's cached failure for the unmodified nixpkgs derivation
            # so we can get a fresh build or a real current error.
            env = (oldAttrs.env or { }) // {
              NIXBUILD_RETRY_LIBADWAITA = "1";
            };
          });

          v4l-utils = prev.v4l-utils.overrideAttrs (oldAttrs: {
            buildInputs =
              prev.lib.subtractLists
                [
                  prev.qt6.qtbase
                  prev.qt6.qt5compat
                  prev.libGLU
                ]
                oldAttrs.buildInputs;

            nativeBuildInputs =
              prev.lib.subtractLists
                [
                  prev.qt6.wrapQtAppsHook
                ]
                oldAttrs.nativeBuildInputs;

            mesonFlags =
              builtins.filter
                (
                  flag:
                  !builtins.elem flag [
                    "-Dqv4l2=enabled"
                    "-Dqvidcap=enabled"
                  ]
                )
                oldAttrs.mesonFlags
              ++ [
                "-Dqv4l2=disabled"
                "-Dqvidcap=disabled"
              ];
          });

          mutter = prev.mutter.overrideAttrs (oldAttrs: rec {
            version = "50.0";

            src = prev.fetchurl {
              url = "mirror://gnome/sources/mutter/50/mutter-${version}.tar.xz";
              hash = "sha256-mHBZUCOpqv3kvcEfeopsR10TgupWs2nHYje97q1yFls=";
            };

            buildInputs = replaceInputs oldAttrs.buildInputs [
              prev.gsettings-desktop-schemas
              prev.pipewire
            ] [
              final.gsettings-desktop-schemas
              final.pipewire
            ];

            passthru = oldAttrs.passthru // {
              libmutter_api_version = "18";
              libdir = "${final.mutter}/lib/mutter-18";
            };

            meta = oldAttrs.meta // {
              changelog = "https://gitlab.gnome.org/GNOME/mutter/-/releases/${version}";
            };
          });

          gnome-shell = prev.gnome-shell.overrideAttrs (oldAttrs: rec {
            version = "50.0";

            src = prev.fetchurl {
              url = "mirror://gnome/sources/gnome-shell/50/gnome-shell-${version}.tar.xz";
              hash = "sha256-hZUvvUkpz+YTuHayI34NE0ZLDCeIuKmGf7UcJgJVsOM=";
            };

            patches =
              builtins.filter (patch: builtins.baseNameOf (toString patch) != "shew-gir-path.patch") oldAttrs.patches
              ++ [
                ./shew-gir-path-50.patch
              ];

            buildInputs = replaceInputs oldAttrs.buildInputs [
              prev.gsettings-desktop-schemas
              prev.gjs
              prev.mutter
              prev.pipewire
            ] [
              final.gsettings-desktop-schemas
              final.gjs
              final.mutter
              final.pipewire
            ];

            preInstall = ''
              schemadir="$out/share/glib-2.0/schemas"
              mkdir -p "$schemadir"
              cp "${final.glib.getSchemaPath final.mutter}/org.gnome.mutter.gschema.xml" "$schemadir"
            '';

            meta = oldAttrs.meta // {
              changelog = "https://gitlab.gnome.org/GNOME/gnome-shell/-/releases/${version}";
            };
          });
        };
    in
    {
      overlays.default = overlay;
    }
    // flake-utils.lib.eachDefaultSystem (
      system:
      let
        pkgs = import nixpkgs {
          inherit system;
          overlays = [ overlay ];
        };
      in
      {
        packages.default = pkgs.gnome-shell;
        packages.gnome-shell = pkgs.gnome-shell;
        packages.gjs = pkgs.gjs;
        packages.gsettings-desktop-schemas = pkgs.gsettings-desktop-schemas;
        packages.mutter = pkgs.mutter;
        packages.pipewire = pkgs.pipewire;
      }
    );
}
