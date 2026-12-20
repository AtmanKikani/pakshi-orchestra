# ONNX Runtime looks its Java classes up from native code; R8 must not rename or drop them.
-keep class ai.onnxruntime.** { *; }
