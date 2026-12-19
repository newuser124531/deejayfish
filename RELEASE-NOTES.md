# DeejayFish 1.1.15

DeejayFish releases its local audio output after about five seconds of idle time, allowing Sailfish to suspend the audio sink. Playback restores the output on play or resume. If the audio device fails to reopen, the next playback attempt retries recovery. Thanks to @solboki for the idle audio contribution.

Close DeejayFish before updating through Harpoon. The ARM64 RPM is the installable update. The supplemental merge ZIP contains the Git commit for the tested audio changes.

[Installation](https://github.com/newuser124531/deejayfish/blob/v1.1.15/docs/INSTALLATION.md) · [Device tests](https://github.com/newuser124531/deejayfish/blob/v1.1.15/tests/DEVICE-TESTS.md)
