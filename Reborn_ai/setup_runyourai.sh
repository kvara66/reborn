#!/bin/bash
# runyour.ai GPU 서버 초기 세팅 스크립트
# 새 GPU로 바꿀 때마다 실행: bash ~/runyourai/reborn/Reborn_ai/setup_runyourai.sh

set -e
REBORN_DIR="/home/ubuntu/runyourai/reborn/Reborn_ai"

echo "=== [1/4] 서버 패키지 설치 ==="
pip install -r "$REBORN_DIR/requirements.txt" -q

echo "=== [2/4] GPT-SoVITS 패키지 설치 ==="
pip install -r "$REBORN_DIR/GPT_SoVITS/requirements.txt" -q
pip install pytorch-lightning -q  # GPT-SoVITS requirements에 누락됨

echo "=== [3/4] JupyterLab 킬 후 uvicorn 시작 ==="
pkill -f jupyter-lab 2>/dev/null || true
pkill -f uvicorn 2>/dev/null || true
sleep 2
nohup bash -c "cd $REBORN_DIR && python3 -u -m uvicorn server:app --host 0.0.0.0 --port 8888 > /home/ubuntu/server.log 2>&1" > /dev/null 2>&1 &
disown
echo "uvicorn 시작됨 (포트 8888)"
sleep 5

echo "=== [4/4] Cloudflare 터널 시작 ==="
if [ ! -f /tmp/cloudflared ]; then
    wget -q https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-amd64 -O /tmp/cloudflared
    chmod +x /tmp/cloudflared
fi
pkill -f cloudflared 2>/dev/null || true
sleep 1
nohup bash -c "/tmp/cloudflared tunnel --url http://localhost:8888 > /home/ubuntu/tunnel.log 2>&1" > /dev/null 2>&1 &
disown
sleep 8

TUNNEL_URL=$(grep -o 'https://[^ ]*trycloudflare[^ ]*' /home/ubuntu/tunnel.log | head -1)
echo ""
echo "=============================="
echo "✅ 세팅 완료!"
echo "서버 URL: $TUNNEL_URL"
echo ""
echo "다음 작업:"
echo "1. Flutter config.dart의 _runpodUrl 을 위 URL 도메인으로 교체"
echo "2. .env SERVER_URL 업데이트: sed -i 's|SERVER_URL=.*|SERVER_URL=\"$TUNNEL_URL\"|' $REBORN_DIR/.env"
echo "3. TTS 워밍업 2~3분 대기 후 폰 테스트"
echo "=============================="
