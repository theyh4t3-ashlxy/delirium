{ stdenvNoCC }:

stdenvNoCC.mkDerivation {
  pname = "delirium-sddm";
  version = "1.0.0";

  src = ./.;

  dontBuild = true;

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/share/sddm/themes/delirium"
    cp Main.qml metadata.desktop theme.conf "$out/share/sddm/themes/delirium/"
    runHook postInstall
  '';
}
