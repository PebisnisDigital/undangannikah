# BuatQRIS — Undangan Digital
Separate merchant, separate project, separate webhook. BADAI is not modified.
Set these secrets in the Undangan Digital Supabase Edge Functions secrets dashboard: BUATQRIS_ACCOUNT_ID, BUATQRIS_SECRET_TOKEN, BUATQRIS_SIGNING_SECRET, BUATQRIS_MODE=test. Do not paste credentials into chat or commit them. Keep mode disabled until configured. Test mode only: live payments intentionally unsupported. Use provider sandbox only, not real money.
Callback: https://hbwqbmpmguzcunaolmnz.supabase.co/functions/v1/undangan-buatqris
Provider API: https://api.buatqris.site; api_create_qris / api_check_status, X-BuatQris-Signature sha256=HMAC-SHA256 of raw body.
Only service_role can reserve/settle; amount and total must match provider evidence; test payments never grant entitlement. Ambiguous creation held for reconciliation. Never override paid status from browser.
Before live: test signature failures, cross-account access, duplicate callbacks, provider amount/reference/test flags, expiry, payment reconciliation, refund, publication access and actual merchant configuration. Live mode and manual transfer intentionally not enabled.

Update: dukungan live tersedia dengan gerbang persetujuan. Ikuti BUATQRIS-LIVE.md; konfigurasi produksi belum disetujui dan pembayaran nyata belum diuji.
