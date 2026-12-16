#!/bin/bash
# Testa cada site até 3 vezes (com 20 s de intervalo) antes de dizer que caiu,
# para não avisar por uma falha de segundos. Guarda em estado.txt quem está fora
# e desde quando, para avisar só na queda e na volta, sem repetir.
set -u
ESTADO=estado.txt
touch "$ESTADO"

# Se o Telegram recusar (token trocado, bot fora do grupo), o job termina com
# erro no fim: o GitHub marca falha e manda e-mail ao dono do repositório.
FALHA_TELEGRAM=0
enviar() {
  local resp
  resp=$(curl -s -m 20 "https://api.telegram.org/bot${TELEGRAM_BOT_TOKEN}/sendMessage" \
    --data-urlencode "chat_id=${TELEGRAM_CHAT_ID}" \
    --data-urlencode "text=$1")
  if [ "$(echo "$resp" | jq -r '.ok' 2>/dev/null)" != "true" ]; then
    echo "::error::Telegram recusou a mensagem: $(echo "$resp" | jq -r '.description' 2>/dev/null)"
    FALHA_TELEGRAM=1
  fi
}

hora() { TZ=America/Sao_Paulo date -d "@$1" '+%d/%m %H:%M'; }

# CRM: a página de login abre E o banco e o Redis respondem na rota de saúde.
checar_crm() {
  local code saude
  code=$(curl -s -o /dev/null -m 20 -w '%{http_code}' https://crm.bossmidias.com/login)
  [ "$code" = "200" ] || { echo "login respondeu $code"; return 1; }
  saude=$(curl -s -m 20 https://crm.bossmidias.com/api/v1/health)
  [ "$(echo "$saude" | jq -r '.data.checks.supabase.status' 2>/dev/null)" = "ok" ] || { echo "banco fora"; return 1; }
  [ "$(echo "$saude" | jq -r '.data.checks.redis.status' 2>/dev/null)" = "ok" ] || { echo "redis fora"; return 1; }
  return 0
}

checar_app() {
  local code
  code=$(curl -s -o /dev/null -m 20 -w '%{http_code}' https://app.bossmidias.com/)
  [ "$code" = "200" ] || { echo "respondeu $code"; return 1; }
  return 0
}

if [ "${TESTE:-false}" = "true" ]; then
  enviar "[Monitor Boss] ✅ Teste: o monitor está ligado. Vou avisar aqui se o CRM (crm.bossmidias.com) ou o app (app.bossmidias.com) cair, e quando voltar."
fi

if [ "${MENSAL:-false}" = "true" ]; then
  sed -i '/^ultimo_mensal=/d' "$ESTADO"
  echo "ultimo_mensal=$(date -u +%F)" >> "$ESTADO"
fi

agora=$(date +%s)
for alvo in crm app; do
  case $alvo in
    crm) nome="CRM (crm.bossmidias.com)" ;;
    app) nome="App (app.bossmidias.com)" ;;
  esac
  motivo=""
  ok=0
  for tentativa in 1 2 3; do
    if motivo=$(checar_$alvo); then ok=1; break; fi
    [ $tentativa -lt 3 ] && sleep 20
  done
  desde=$(grep "^${alvo}_fora=" "$ESTADO" | cut -d= -f2)
  if [ $ok -eq 0 ]; then
    echo "$alvo: FORA ($motivo)"
    if [ -z "$desde" ]; then
      echo "${alvo}_fora=$agora" >> "$ESTADO"
      enviar "[Monitor Boss] 🔴 $nome fora do ar desde $(hora $agora). Motivo: $motivo."
    fi
  else
    echo "$alvo: ok"
    if [ -n "$desde" ]; then
      sed -i "/^${alvo}_fora=/d" "$ESTADO"
      enviar "[Monitor Boss] 🟢 $nome voltou às $(hora $agora) (ficou fora uns $(( (agora - desde) / 60 )) min)."
    fi
  fi
done

# Grava o estado mesmo com falha no Telegram (o passo seguinte roda sempre).
exit $FALHA_TELEGRAM
