cd "/home/aechmon/pakshi orchestra/tools/model/weights"
B=https://huggingface.co/skytnt/midi-model-tv2o-medium/resolve/main
get(){ for i in $(seq 1 12); do curl -sSL --retry 5 -C - -o "$1" "$2" && return 0; sleep 5; done; return 1; }
get config.json $B/config.json
get model_token.onnx $B/onnx/model_token.onnx
get model_base.onnx $B/onnx/model_base.onnx
echo FETCHDONE
