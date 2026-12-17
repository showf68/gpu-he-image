#!/bin/bash
# Construit les 3 environnements Python + modeles PUBLICS dans /workspace (comme la machine de prod). Execute par le Dockerfile.
set -euxo pipefail
SR=/workspace/icall-gpu; VS=/workspace/voice-sep
mkdir -p "$SR/venvs" "$SR/bluev3" "$SR/turbo-he" "$SR/turbo-he-v11" "$VS"

# --- STT : memes versions que la prod (av==16.1.0, nvidia cublas/cudnn 12 pour ctranslate2)
/usr/bin/python3 -m venv "$SR/venvs/stt"
"$SR/venvs/stt/bin/python" -m pip install -q --upgrade pip
"$SR/venvs/stt/bin/python" -m pip install -q -r /tmp/build/requirements-stt.txt

# --- TTS BlueV3 3.0.1 : venv uv python 3.12, onnxruntime-gpu 1.27.0 (le tag tire onnxruntime CPU : a remplacer)
git clone -q https://github.com/maxmelichov/BlueTTS "$SR/bluev3/src"
git -C "$SR/bluev3/src" checkout -q V3.0.1
V="$SR/venvs/bluev3"
uv venv -q --python /usr/bin/python3.12 "$V"
VIRTUAL_ENV=$V uv pip install -q "$SR/bluev3/src[hebrew]"
VIRTUAL_ENV=$V uv pip uninstall -q onnxruntime onnxruntime-gpu 2>/dev/null || true
VIRTUAL_ENV=$V uv pip install -q --no-deps onnxruntime-gpu==1.27.0
VIRTUAL_ENV=$V uv pip install -q fastapi==0.139.2 uvicorn==0.51.0 phonikud==0.4.1
command -v ffmpeg >/dev/null || { apt-get update -qq && apt-get install -y -qq ffmpeg && rm -rf /var/lib/apt/lists/*; }
"$V/bin/hf" download notmax123/BlueV3-onnx --include "onnx/*" --include "voices/*" --include "frontend/*" --local-dir "$SR/bluev3/bluev3_onnx" >/dev/null
VIRTUAL_ENV=$V uv pip install -q "$SR/bluev3/bluev3_onnx/frontend/polyg2p-0.1.0-cp39-abi3-manylinux_2_34_x86_64.whl"
"$V/bin/python" -c "import onnxruntime as o; print('PROVIDERS', o.__version__, o.get_available_providers())"

# --- voice-sep : venv avec le torch CUDA de la base, ClearVoice (MossFormer2_SS_16K) + checkpoint public
/venv/main/bin/python -m venv --system-site-packages "$VS/venv"
"$VS/venv/bin/pip" install -q clearvoice==0.1.2 flask gunicorn
"$VS/venv/bin/python" -c "from huggingface_hub import snapshot_download as s; s('alibabasglab/MossFormer2_SS_16K', local_dir='$VS/checkpoints/MossFormer2_SS_16K')"

# --- amorceur de demarrage (supervisor, generique)
install -m 0755 /tmp/build/bootstrap.sh /opt/supervisor-scripts/icall-bootstrap.sh
install -m 0644 /tmp/build/bootstrap.conf /etc/supervisor/conf.d/icall-bootstrap.conf
du -sh "$SR" "$VS"
echo BUILD_STACK_OK
