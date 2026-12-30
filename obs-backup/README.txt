OBS recovery backup — 2026-12-30

The scene collection contains the camera layout, sources, filters, transforms and mixer levels. Import Retro_Stream_Setup.json using OBS > Scene Collection > Import.

The scanlines and posterization LUT are included. The TV frame (night_webcam_16x9.png) is excluded from Git because its license prohibits redistribution. Obtain it from mono-studio's RETRO TV ROOM free sample or use a replacement. The export references original paths; use OBS > Scene Collection > Check for Missing Files or relink sources and LUT after restoring.

Multistream_setup/basic.ini contains the exported profile's video, audio and output settings, with the panel cookie ID removed. To restore, try OBS > Profile > Import and select the Multistream_setup folder.

The Restream service file and stream key are deliberately omitted. Reconnect Restream and supply the key securely after restoring. Re-select the camera, microphone and screen capture devices if needed, and verify audio levels before streaming.

Import and device relinking have not been tested.