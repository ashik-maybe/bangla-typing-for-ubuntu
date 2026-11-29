# বাংলা টাইপিং — Ubuntu, flavours, Mint, and Debian

One command installs Bangla typing. Avro phonetic plus Probhat, Munir Optima, National/Jatiya, Avro Easy, Bornona, and Khipro layouts.

```bash
curl -fsSL https://raw.githubusercontent.com/ashik-maybe/bangla-typing-for-ubuntu/main/install.sh | bash
```

Five progress steps. Clear errors with next steps. Summary when done.

## Supported systems

- Ubuntu 24.04 LTS, 25.10, and 26.04 LTS.
- Official Ubuntu flavours: Kubuntu, Xubuntu, Lubuntu, Ubuntu MATE, Ubuntu Budgie, Ubuntu Cinnamon, Ubuntu Studio, Edubuntu, Ubuntu Kylin, and Ubuntu Unity.
- Linux Mint 22.x, which uses the Ubuntu 24.04 build.
- Debian 12 and 13, plus derivatives detected through `ID_LIKE`.

Both amd64 and arm64 are published for every target.

## Desktop mapping

IBus: Ubuntu, Edubuntu, Ubuntu Cinnamon, Linux Mint Cinnamon.

Fcitx5: Kubuntu, Xubuntu, Lubuntu, Ubuntu MATE, Ubuntu Budgie, Ubuntu Studio, Linux Mint MATE/Xfce.

Ubuntu Unity and Ubuntu Kylin need manual registration; the installer writes the session environment, autostart, and Fcitx5 profile for them.

## Choose a source

Default is `auto`: our SHA256-verified `.deb` from GitHub Releases.

```bash
bash install.sh --source=release    # our .deb only
bash install.sh --source=build      # build locally with Podman
bash install.sh --source=system     # official m17n, fixed layouts only
bash install.sh --channel=nightly   # latest upstream commit
bash install.sh --remove            # undo
```

`--source=system` has no Avro phonetic. `BANGLA_SOURCE`, `BANGLA_CHANNEL`, `BANGLA_BACKEND`, and `NO_COLOR` environment variables work too. Run `bash install.sh --help`.

## After install

Press `Super+Space` to switch input source. If nothing appears, log out and back in once.

## Uninstall

```bash
curl -fsSL https://raw.githubusercontent.com/ashik-maybe/bangla-typing-for-ubuntu/main/uninstall.sh | bash
# or, from a checkout:
bash install.sh --remove
```

Removal uses `~/.local/share/bangla-typing-for-ubuntu/manifest`. It removes only what the installer added. **Bengali fonts and shared IBus/Fcitx5 frameworks are kept.**

<details>
<summary>How it works</summary>

1. Detects distro by `ID`, `UBUNTU_CODENAME`, or `VERSION_CODENAME`, and maps to the right release package.
2. Downloads the matching `.deb` and checks `SHA256SUMS`.
3. Installs it with `apt-get`, which resolves dependencies from official repos.
4. Runs `openbangla-gui --setup-system` on supported desktops; writes Fcitx5 profile and session env otherwise.
5. Verifies the package and input-source registration.

If no release exists, `--source=build` builds locally. `--source=system` installs official m17n layouts only.

</details>

<details>
<summary>Build and release</summary>

`Containerfile` builds the same DEBs the workflow publishes. It pins upstream to `UPSTREAM_COMMIT` and uses `-DENABLE_BOTH=ON`.

```bash
podman build \
  --build-arg "DIST_ID=ubuntu" \
  --build-arg "DIST_VERSION=24.04" \
  --build-arg "OBK_REF=$(cat UPSTREAM_COMMIT)" \
  -t bangla-deb .
cid="$(podman create bangla-deb)"
mkdir -p artifacts
podman cp "$cid:/debs/." artifacts/
podman rm "$cid"
```

Tagging `v$(cat VERSION)` triggers `.github/workflows/release.yml`: Ubuntu 24.04/25.10/26.04 and Debian 12/13, each amd64 and arm64, published with `SHA256SUMS`.

A weekly workflow opens a PR when upstream `version.txt` or the `develop` commit changes. A daily workflow publishes a `nightly` release. Stable stays human-gated.

</details>

## Checks

```bash
shellcheck install.sh tests/detect_test.sh uninstall.sh
bash -n install.sh
bash tests/detect_test.sh
```

## Related

Fedora: [bangla-typing-for-fedora](https://github.com/ashik-maybe/bangla-typing-for-fedora)
