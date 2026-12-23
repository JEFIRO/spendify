package com.devjefiro.financas

import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity: FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Modelo e versões, para o diagnóstico do piloto. Nada que identifique
        // o aparelho: nem serial, nem IMEI, nem id de publicidade.
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.devjefiro.financas/aparelho"
        ).setMethodCallHandler { pedido, resposta ->
            if (pedido.method != "ler") {
                resposta.notImplemented()
                return@setMethodCallHandler
            }
            val app = packageManager.getPackageInfo(packageName, 0)
            @Suppress("DEPRECATION")
            val build = if (Build.VERSION.SDK_INT >= 28) app.longVersionCode
                else app.versionCode.toLong()
            resposta.success(
                mapOf(
                    "versao" to (app.versionName ?: "desconhecida"),
                    "build" to build.toString(),
                    "modelo" to Build.MODEL,
                    "sistema" to "Android ${Build.VERSION.RELEASE}"
                )
            )
        }
    }
}
