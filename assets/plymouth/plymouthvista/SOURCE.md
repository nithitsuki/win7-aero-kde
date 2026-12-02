# PlymouthVista

Source: https://github.com/furkrn/PlymouthVista
Commit: e2b9605a7b4d649bb0e314cce8bbe9912633cfef

This is the upstream Windows 7 / Windows Vista Plymouth theme. The copy in
this directory is configured for Windows 7 mode:

- UseLegacyBootScreen = 0 (Windows 7 boot screen)
- UseShadow = 1
- AuthuiStyle = 7
- Pref = 3 (no systemd fade helper services)
- BootSlowdown = 0

Two small changes were needed for the initramfs:

- `PlymouthVista.plymouth` declares `Font=Segoe UI` and
  `MonospaceFont=Lucida Console`, so the mkinitcpio hook copies both fonts.
- `global.CopyrightText` uses the ASCII `(C)` instead of U+00A9. The script
  plugin in the initramfs renders the UTF-8 sign as an empty box.

The text and blur images (text*.png, blur*.png) were generated with the
upstream gen_blur.sh using Segoe UI. Code is MIT licensed (see LICENSE).
The Windows images belong to Microsoft Corporation; this project is a
fan-made, non-commercial recreation, as stated by the upstream README.