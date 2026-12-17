# Image de base GPU hebreu (STT turbo-he + TTS BlueV3 + voice-sep) : SEULEMENT du logiciel libre et des modeles publics.
# Aucun code maison, aucun poids prive, aucun secret : tout cela arrive au 1er demarrage par ICALL_FETCH_B64 (voir bootstrap.sh).
# Meme base que la machine de prod (vastai/pytorch:cuda-13.2.1-auto). Pas d'ENV : Vast recopie les ENV de l'image dans /etc/environment.
FROM vastai/pytorch:cuda-13.2.1-auto
COPY requirements-stt.txt requirements-bluev3.txt requirements-voicesep.txt build-stack.sh bootstrap.sh bootstrap.conf /tmp/build/
RUN bash /tmp/build/build-stack.sh && rm -rf /tmp/build/requirements-*.txt /tmp/freeze.* /root/.cache
