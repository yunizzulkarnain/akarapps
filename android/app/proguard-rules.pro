# ML Kit text recognition (screenshots): the plugin can also use the
# Chinese, Devanagari, Japanese and Korean models, which we don't include
# (Latin only). Let the shrinker skip those optional classes.
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**
