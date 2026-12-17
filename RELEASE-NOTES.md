# DeejayFish 1.1.13

This release adds an automatic migration for the 1.1.11 cleanup stall during Harpoon updates. Close DeejayFish and select **Update** in Harpoon. The RPM handles the outgoing 1.1.11 watchdog on kernels that support process-descriptor signalling.

For devices that lack process-descriptor signalling, the supplied deploy script can migrate 1.1.11. The RPM includes Deezer link registration and preserves the existing app data.

[Installation](https://github.com/newuser124531/deejayfish/blob/v1.1.13/docs/INSTALLATION.md) · [Device tests](https://github.com/newuser124531/deejayfish/blob/v1.1.13/tests/DEVICE-TESTS.md)
