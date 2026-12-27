# flutter_local_notifications guarda las alertas programadas con Gson. Sin estas
# reglas, en release R8 borra los tipos genéricos y falla con «Missing type parameter».
-keepattributes Signature,*Annotation*
-keep class com.dexterous.** { *; }
-keep class com.google.gson.reflect.TypeToken { *; }
-keep class * extends com.google.gson.reflect.TypeToken
-keepclassmembers,allowobfuscation class * {
  @com.google.gson.annotations.SerializedName <fields>;
}
