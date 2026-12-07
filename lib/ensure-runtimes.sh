#!/usr/bin/env bash
# lib/ensure-runtimes.sh
# Make sure python 3.11+ and Node.js exist before the kit installs. If either is
# missing, install it automatically with the platform package manager (brew on
# macOS, apt/dnf/pacman/zypper on Linux), then carry on. Never fails the install -
# a still-missing runtime downgrades to a warning so the rest of the kit lands.

. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/mahi-common.sh"

py_ok() {
    local c v
    c="$(find_python)" || return 1
    v="$("$c" -c 'import sys; print("%d.%d" % sys.version_info[:2])' 2>/dev/null)" || return 1
    [ "$(printf '%s' "$v" | cut -d. -f1)" -ge 3 ] || return 1
    [ "$(printf '%s' "$v" | cut -d. -f2)" -ge 11 ] || return 1
    return 0
}

node_ok() {
    # find_node, not bare `have node`: the resolver makes a second attempt after
    # refreshing PATH, so a nodejs.org install made during this shell is visible here.
    find_node >/dev/null 2>&1 || return 1
    return 0
}

run_root() {
    # run a package-manager command, elevating only when needed
    if [ "$(id -u)" = "0" ]; then "$@"; else
        if have sudo; then sudo "$@"; else
            say_warn "no sudo and not root - cannot install $*"
            return 1
        fi
    fi
}

install_python() {
    say_step "installing python3 via the system package manager"
    if have brew; then
        brew install python@3.12 || brew install python3 || return 1
        return 0
    fi
    if have apt-get; then run_root apt-get update -qq && run_root apt-get install -y python3 python3-venv python3-pip && return 0; fi
    if have dnf;    then run_root dnf install -y python3 python3-pip && return 0; fi
    if have pacman; then run_root pacman -Sy --noconfirm python && return 0; fi
    if have zypper; then run_root zypper --non-interactive install python3 && return 0; fi
    return 1
}

install_node() {
    say_step "installing Node.js via the system package manager"
    if have brew; then
        brew install node || return 1
        return 0
    fi
    if have apt-get; then run_root apt-get update -qq && run_root apt-get install -y nodejs npm && return 0; fi
    if have dnf;    then run_root dnf install -y nodejs npm && return 0; fi
    if have pacman; then run_root pacman -Sy --noconfirm nodejs npm && return 0; fi
    if have zypper; then run_root zypper --non-interactive install nodejs npm && return 0; fi
    return 1
}

say_step "runtime check (python + node)"

if py_ok; then
    say_ok "python present"
else
    say_warn "python not found - installing automatically"
    # Package managers write to system locations this shell's PATH was snapshotted
    # before; refresh once so the recheck below sees the new interpreter.
    refresh_runtime_path
    if install_python && py_ok; then
        say_ok "python installed"
    else
        say_warn "python still missing - kit installs anyway, mcp pack and config fragment will skip"
    fi
fi

if node_ok; then
    say_ok "node present"
else
    say_warn "node not found - installing automatically"
    refresh_runtime_path
    if install_node && node_ok; then
        say_ok "node installed"
    else
        say_warn "node still missing - kit installs anyway, plugin transpile and server builds will skip"
    fi
fi

exit 0
