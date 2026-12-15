Name: harbour-deejayfish
Summary: DeejayFish - independent native music client for Sailfish OS
Version: 1.1.6
Release: 1
Group: Qt/Qt
License: AGPL-3.0-only AND MIT
ExclusiveArch: aarch64
URL: https://github.com/newuser124531/deejayfish
Source0: %{name}-%{version}.tar.gz
BuildRequires: pkgconfig(sailfishapp)
BuildRequires: pkgconfig(qt5embedwidget)
BuildRequires: pkgconfig(Qt5Core)
BuildRequires: pkgconfig(Qt5Gui)
BuildRequires: pkgconfig(Qt5Qml)
BuildRequires: pkgconfig(Qt5Quick)
BuildRequires: pkgconfig(Qt5Multimedia)
BuildRequires: pkgconfig(Qt5DBus)
BuildRequires: pkgconfig(Qt5Concurrent)
BuildRequires: pkgconfig(Qt5Network)
BuildRequires: pkgconfig(alsa)
BuildRequires: desktop-file-utils
BuildRequires: gcc-c++
BuildRequires: git
BuildRequires: curl
Requires: sailfishsilica-qt5
Requires: sailfish-components-webview-qt5
Requires: qt5-qtmultimedia
Requires(post): desktop-file-utils
Requires(postun): desktop-file-utils
Conflicts: harbour-opendeezer

%description
DeejayFish is an unofficial native music, podcast and radio client for
Sailfish OS, powered by the OpenDeezer engine. Regular release for private
use; experimental casting and service compatibility limitations are documented.

%pre
# Refuse updates while the executable is active; never kill the process.
for link in /proc/[0-9]*/exe; do
    target=$(readlink "$link" 2>/dev/null) || continue
    case "$target" in
        /usr/bin/harbour-deejayfish|/usr/bin/harbour-deejayfish\ \(deleted\))
            echo 'Close DeejayFish before installing.' >&2
            exit 1;;
    esac
done
exit 0

%prep
%autosetup -n %{name}-%{version}

%build
# Exercise the real SDK URL parser before building the application.
g++ -std=c++11 -fPIC $(pkg-config --cflags Qt5Core) tests/link_routing.cpp -o link-routing-test $(pkg-config --libs Qt5Core)
./link-routing-test
sh tools/build-core.sh
%qmake5
%make_build

%install
%qmake5_install
desktop-file-validate %{buildroot}%{_datadir}/applications/%{name}.desktop
install -D -m 0644 build/core/upstream-revision.txt %{buildroot}%{_datadir}/%{name}/upstream-revision.txt
install -d %{buildroot}%{_datadir}/%{name}/build-provenance
install -m 0644 SOURCE-SHA256SUMS %{buildroot}%{_datadir}/%{name}/build-provenance/source-sha256sums.txt
install -m 0644 build/core/go-modules.json build/core/go.mod build/core/go.sum build/core/go-version.txt build/core/builder-packages.tsv build/core/security-scan-status.txt %{buildroot}%{_datadir}/%{name}/build-provenance/

if [ -f build/core/govulncheck-passed.txt ]; then
    install -m 0644 build/core/govulncheck.txt build/core/govulncheck-passed.txt %{buildroot}%{_datadir}/%{name}/build-provenance/
fi

install -d %{buildroot}%{_datadir}/%{name}/documentation
install -m 0644 README.md START-HERE.md PRIVACY.md SECURITY.md THIRD-PARTY-NOTICES.md RELEASE-NOTES.md RELEASE-CHECKLIST.md CHANGELOG.md CONTRIBUTING.md %{buildroot}%{_datadir}/%{name}/documentation/
install -d %{buildroot}%{_datadir}/%{name}/documentation/docs %{buildroot}%{_datadir}/%{name}/documentation/tests %{buildroot}%{_datadir}/%{name}/documentation/icons/128x128 %{buildroot}%{_datadir}/%{name}/documentation/icons/172x172
install -m 0644 docs/*.md %{buildroot}%{_datadir}/%{name}/documentation/docs/
install -m 0644 tests/DEVICE-TESTS.md %{buildroot}%{_datadir}/%{name}/documentation/tests/
install -m 0644 icons/128x128/harbour-deejayfish.png %{buildroot}%{_datadir}/%{name}/documentation/icons/128x128/
install -m 0644 icons/172x172/harbour-deejayfish.png %{buildroot}%{_datadir}/%{name}/documentation/icons/172x172/

%post
/usr/bin/update-desktop-database %{_datadir}/applications || :

%postun
/usr/bin/update-desktop-database %{_datadir}/applications || :

%files
%license LICENSE LICENSE.bootstrap build/core/upstream-LICENSE
%{_bindir}/%{name}
%{_datadir}/%{name}
%{_datadir}/applications/%{name}.desktop
%config(noreplace) %{_sysconfdir}/sailjail/permissions/%{name}.profile
%{_datadir}/icons/hicolor/*/apps/%{name}.png
