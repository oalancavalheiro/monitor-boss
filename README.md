# monitor-boss

Testa a cada 5 minutos se `crm.bossmidias.com` e `app.bossmidias.com` estão no ar
e avisa no Telegram quando algum cai e quando volta.

- `monitor.sh`: o teste. Cada site é testado até 3 vezes antes de contar como fora.
- `estado.txt`: quem está fora e desde quando (para não repetir o aviso).
- Segredos (Settings › Secrets and variables › Actions): `TELEGRAM_BOT_TOKEN` e `TELEGRAM_CHAT_ID`.
- Teste manual: aba Actions › Monitor Boss › Run workflow › marcar "Mandar mensagem de teste".
