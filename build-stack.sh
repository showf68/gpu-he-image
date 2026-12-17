#!/bin/bash
# Construit les 3 environnements Python + modeles PUBLICS dans /workspace (comme la machine de prod). Execute par le Dockerfile.
set -euxo pipefail
SR=/workspace/icall-gpu; VS=/workspace/voice-sep
mkdir -p "$SR/venvs" "$SR/bluev3" "$SR/turbo-he" "$SR/turbo-he-v11" "$VS"

# --- STT : memes versions que la prod (av==16.1.0, nvidia cublas/cudnn 12 pour ctranslate2)
/usr/bin/python3 -m venv "$SR/venvs/stt"
"$SR/venvs/stt/bin/python" -m pip install -q --upgrade pip
"$SR/venvs/stt/bin/python" -m pip install -q -r /tmp/build/requirements-stt.txt
"$SR/venvs/stt/bin/python" -m pip freeze | sort > /tmp/freeze.now; grep -v '^#' /tmp/build/requirements-stt.txt | sort > /tmp/freeze.ref
if [ -n "$(comm -23 /tmp/freeze.ref /tmp/freeze.now)" ]; then echo "PARITE VENV stt ECHEC :"; comm -23 /tmp/freeze.ref /tmp/freeze.now | head; exit 1; fi

# --- TTS BlueV3 3.0.1 : venv uv python 3.12, onnxruntime-gpu 1.27.0 (le tag tire onnxruntime CPU : a remplacer)
git clone -q https://github.com/maxmelichov/BlueTTS "$SR/bluev3/src"
git -C "$SR/bluev3/src" checkout -q V3.0.1
V="$SR/venvs/bluev3"
uv venv -q --python /usr/bin/python3.12 "$V"
VIRTUAL_ENV=$V uv pip install -q "$SR/bluev3/src[hebrew]"
# 17/12 : gel EXACT des versions de la prod (machine de production) : tout ce qui est dans requirements-bluev3.txt est force a la version de G.
VIRTUAL_ENV=$V uv pip install -q -r /tmp/build/requirements-bluev3.txt
VIRTUAL_ENV=$V uv pip uninstall -q onnxruntime onnxruntime-gpu 2>/dev/null || true
VIRTUAL_ENV=$V uv pip install -q --no-deps onnxruntime-gpu==1.27.0
command -v ffmpeg >/dev/null || { apt-get update -qq && apt-get install -y -qq ffmpeg && rm -rf /var/lib/apt/lists/*; }
"$V/bin/hf" download notmax123/BlueV3-onnx --include "onnx/*" --include "voices/*" --include "frontend/*" --local-dir "$SR/bluev3/bluev3_onnx" >/dev/null
VIRTUAL_ENV=$V uv pip install -q "$SR/bluev3/bluev3_onnx/frontend/polyg2p-0.1.0-cp39-abi3-manylinux_2_34_x86_64.whl"
"$V/bin/python" -c "import onnxruntime as o; print('PROVIDERS', o.__version__, o.get_available_providers())"
# 17/12 : garde de parite des versions (le build ECHOUE si un venv derive de la prod ; sinon on decouvre l'ecart en production)
VIRTUAL_ENV=$V uv pip freeze 2>/dev/null | sed '/ @ file/d' | sort > /tmp/freeze.now
grep -v '^#' /tmp/build/requirements-bluev3.txt | sort > /tmp/freeze.ref
if [ -n "$(comm -23 /tmp/freeze.ref /tmp/freeze.now)" ]; then echo "PARITE VENV bluev3 ECHEC :"; comm -23 /tmp/freeze.ref /tmp/freeze.now | head; exit 1; fi

# --- voice-sep : venv avec le torch CUDA de la base, ClearVoice (MossFormer2_SS_16K) + checkpoint public
/venv/main/bin/python -m venv --system-site-packages "$VS/venv"
"$VS/venv/bin/pip" install -q -r /tmp/build/requirements-voicesep.txt
"$VS/venv/bin/pip" freeze --local | sort > /tmp/freeze.now; grep -v '^#' /tmp/build/requirements-voicesep.txt | sort > /tmp/freeze.ref
if [ -n "$(comm -23 /tmp/freeze.ref /tmp/freeze.now)" ]; then echo "PARITE VENV voice-sep ECHEC :"; comm -23 /tmp/freeze.ref /tmp/freeze.now | head; exit 1; fi
"$VS/venv/bin/python" -c "from huggingface_hub import snapshot_download as s; s('alibabasglab/MossFormer2_SS_16K', local_dir='$VS/checkpoints/MossFormer2_SS_16K')"

# --- amorceur de demarrage (supervisor, generique)
install -m 0755 /tmp/build/bootstrap.sh /opt/supervisor-scripts/icall-bootstrap.sh
install -m 0644 /tmp/build/bootstrap.conf /etc/supervisor/conf.d/icall-bootstrap.conf
du -sh "$SR" "$VS"
echo BUILD_STACK_OK
