# Só valem na versão final, que encolhe o código. O Flutter lê este arquivo
# sozinho.
#
# O plugin de avisos guarda os agendamentos com o Gson, que precisa saber o tipo
# do que está na lista. Sem estas regras o tipo some, agendar dá erro e nenhum
# aviso toca. A partir do flutter_local_notifications 19 elas vêm no próprio
# plugin, e este arquivo pode sair.
-keepattributes Signature
-keepattributes *Annotation*
-keep class * extends com.google.gson.TypeAdapter
-keep class * implements com.google.gson.TypeAdapterFactory
-keep class * implements com.google.gson.JsonSerializer
-keep class * implements com.google.gson.JsonDeserializer
-keepclassmembers,allowobfuscation class * {
  @com.google.gson.annotations.SerializedName <fields>;
}
-keep,allowobfuscation,allowshrinking class com.google.gson.reflect.TypeToken
-keep,allowobfuscation,allowshrinking class * extends com.google.gson.reflect.TypeToken
