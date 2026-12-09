#!/bin/bash

set -eoux pipefail

# Keep the base release identity; this variant does not ship a release RPM.

RAKUOS_SYSTEM_PKG="rakuos-system-kirigami"
RAKUOS_SOFTWARE_PKG="rakuos-software-kirigami"
RAKUOS_WELCOME_PKG="rakuos-welcome-kirigami"

if [ "${RAKUOS_STAGING:-0}" = "1" ]; then
    RAKUOS_SYSTEM_PKG="rakuos-system-staging-kirigami"
    RAKUOS_SOFTWARE_PKG="rakuos-software-staging-kirigami"
    RAKUOS_WELCOME_PKG="rakuos-welcome-staging-kirigami"
fi

rakuos_app_packages=(
    "${RAKUOS_SOFTWARE_PKG}"
    "${RAKUOS_SYSTEM_PKG}"
    "${RAKUOS_WELCOME_PKG}"
)

# Install staging-aware RakuOS app variants.
rum install -y --exclude='plasma-*' --exclude=kwin --exclude='kwin-*' \
    --exclude='sddm*' --exclude=pam-kwallet --exclude=kwalletmanager5 \
    "${rakuos_app_packages[@]}"

# Verify each requested package/capability is satisfied by something installed.
# Some repos can satisfy stable names via staging-named provider packages.
for requested in "${rakuos_app_packages[@]}"; do
    if ! rpm -q --whatprovides "${requested}" >/dev/null 2>&1; then
        echo "Required package/capability not installed: ${requested}" >&2
        exit 1
    fi
    provider="$(rpm -q --whatprovides "${requested}" | head -n 1)"
    echo "[rakuos] ${requested} is provided by ${provider}"
done

# Some KDE/Qt apps legitimately pull Plasma runtime components (themes, libs,
# activities helpers). Reject only full Plasma session/display-manager pieces.
unexpected_desktop_pkgs="$(
    rpm -qa --qf '%{NAME}\n' \
        | grep -E '^(plasma-desktop($|-)|plasma-workspace($|-)|plasma-workspace-wayland($|-)|plasma-login-manager($|-)|kwin($|-)|sddm($|-))' \
        || true
)"
if [ -n "${unexpected_desktop_pkgs}" ]; then
    echo 'Unexpected Plasma session or display-manager packages in the image:' >&2
    printf '%s\n' "${unexpected_desktop_pkgs}" >&2
    exit 1
fi

# Check the installed session and validate the system fallback without a display.
if [ ! -x /usr/bin/noctalia-greeter-session ]; then
    echo 'Missing expected executable: /usr/bin/noctalia-greeter-session' >&2
    exit 1
fi
if [ ! -x /usr/bin/start-umbriel ]; then
    echo 'Missing expected executable: /usr/bin/start-umbriel' >&2
    exit 1
fi
if [ ! -r /usr/share/wayland-sessions/umbriel.desktop ]; then
    echo 'Missing expected session file: /usr/share/wayland-sessions/umbriel.desktop' >&2
    exit 1
fi
XDG_CONFIG_HOME=/nonexistent XDG_CONFIG_DIRS=/etc/xdg umbriel config validate

printf '\n# Noctalia Qt dynamic app packages\n' >> /usr/share/rakuos/protected-packages.txt
printf '%s\n' "${rakuos_app_packages[@]}" >> /usr/share/rakuos/protected-packages.txt

systemctl enable greetd.service
systemctl set-default graphical.target
