{
  pkgs ? import ../../utils/default/pkgs.nix,
  os ? import ../../utils/default/os.nix,
  arch ? pkgs.callPackage ../../utils/default/arch.nix { },
}:

let
  name = "harfbuzz";
  packageLock = (import ../../../packages.lock.nix).${name};
  inherit (packageLock) version;

  callPackage = pkgs.lib.callPackageWith { inherit pkgs os arch; };
  nativeFile = callPackage ../../utils/native-file/default.nix { };
  crossFile = callPackage ../../utils/cross-file/default.nix { };

  nativeBuildInputs = [
    pkgs.meson
    pkgs.ninja
    pkgs.pkg-config
    pkgs.python3
  ];

  pname = import ../../utils/name/package.nix name;
  src = callPackage ../../utils/fetch-tarball/default.nix {
    name = "${pname}-source-${version}";
    inherit (packageLock) url sha256;
  };
  shebangPatchedSource = callPackage ../../utils/patch-shebangs/default.nix {
    name = "${pname}-shebang-patched-source-${version}";
    inherit src;
    inherit nativeBuildInputs;
  };
  patchedSource = pkgs.runCommand "${pname}-patched-source-${version}" { } ''
    cp -R ${shebangPatchedSource} $out
    chmod -R u+w $out

    # Newer Xcode/macOS SDKs no longer declare the GNU-style `sincosf`; Apple only
    # ships `__sincosf` (identical signature). Patch the source directly because
    # Meson does not reliably propagate CXXFLAGS through this cross-file setup.
    substituteInPlace "$out/src/OT/glyf/VarCompositeGlyph.hh" \
      --replace-fail "sincosf (rotation, &s, &c);" "__sincosf (rotation, &s, &c);"
  '';
in

pkgs.stdenvNoCC.mkDerivation {
  name = "${pname}-${os}-${arch}-${version}";
  pname = pname;
  inherit version;
  src = patchedSource;
  dontUnpack = true;
  enableParallelBuilding = true;
  inherit nativeBuildInputs;
  configurePhase = ''
    meson setup build $src \
      --native-file ${nativeFile} \
      --cross-file ${crossFile} \
      --prefix=$out \
      -Dglib=disabled \
      -Dgobject=disabled \
      -Dcairo=disabled \
      -Dchafa=disabled \
      -Dicu=disabled \
      -Dgraphite=disabled \
      -Dgraphite2=disabled \
      -Dfreetype=disabled \
      -Dgdi=disabled \
      -Ddirectwrite=disabled \
      -Dcoretext=enabled \
      -Dtests=disabled \
      -Dintrospection=disabled \
      -Ddocs=disabled \
      -Dbenchmark=disabled \
      -Dicu_builtin=false \
      -Dexperimental_api=false \
      -Dragel_subproject=false \
      -Dfuzzer_ldflags=
  '';
  buildPhase = ''
    meson compile -vC build
  '';
  installPhase = ''
    meson install -C build
  '';
}
