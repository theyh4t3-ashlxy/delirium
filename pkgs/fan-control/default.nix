{ lib
, python3
, gtk4
, libadwaita
, gobject-introspection
, wrapGAppsHook4
}:

python3.pkgs.buildPythonApplication rec {
  pname = "fan-control";
  version = "1.0.0";
  pyproject = false;

  src = ./.;

  nativeBuildInputs = [
    gobject-introspection
    wrapGAppsHook4
  ];

  buildInputs = [
    gtk4
    libadwaita
  ];

  propagatedBuildInputs = with python3.pkgs; [
    pygobject3
  ];

  dontWrapGApps = true;

  installPhase = ''
    runHook preInstall

    mkdir -p $out/${python3.sitePackages}
    cp -r fanctl $out/${python3.sitePackages}/
    find $out/${python3.sitePackages}/fanctl \( -name '__pycache__' -o -name '*.pyc' \) -exec rm -rf {} +

    mkdir -p $out/bin
    cp app.py $out/bin/fan-control
    cp daemon.py $out/bin/fan-control-daemon
    cp cli.py $out/bin/fanctl
    chmod +x $out/bin/*

    mkdir -p $out/share/applications
    cp fan-control.desktop $out/share/applications/

    mkdir -p $out/share/dbus-1/system.d
    cp org.thinkpad.FanControl.conf $out/share/dbus-1/system.d/

    runHook postInstall
  '';

  preFixup = ''
    wrapProgram "$out/bin/fan-control" \
      "''${gappsWrapperArgs[@]}" \
      --prefix PYTHONPATH : "$out/${python3.sitePackages}"
    for prog in "$out/bin/fan-control-daemon" "$out/bin/fanctl"; do
      wrapProgram "$prog" \
        --prefix PYTHONPATH : "$out/${python3.sitePackages}"
    done
  '';

  meta = with lib; {
    description = "ThinkPad fan curve and thermal controller";
    platforms = platforms.linux;
    mainProgram = "fanctl";
  };
}
