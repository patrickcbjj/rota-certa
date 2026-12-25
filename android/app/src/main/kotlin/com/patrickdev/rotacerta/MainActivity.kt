package com.patrickdev.rotacerta

import android.app.Activity
import android.content.Intent
import android.location.Address
import android.location.Geocoder
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.speech.RecognizerIntent
import androidx.core.content.FileProvider
import androidx.core.content.pm.PackageInfoCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.MessageDigest
import java.util.Locale
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private lateinit var canal: MethodChannel
    private val tarefas = Executors.newFixedThreadPool(3)
    private val principal = Handler(Looper.getMainLooper())
    private val brasil = Locale.forLanguageTag("pt-BR")
    private var esperaVoz: MethodChannel.Result? = null
    private var compartilhado: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        compartilhado = lerCompartilhado(intent)
        canal = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "rotacerta")
        canal.setMethodCallHandler(::atender)
    }

    private fun atender(c: MethodCall, r: MethodChannel.Result) {
        when (c.method) {
            "enderecos" -> {
                val lat = c.argument<Double>("lat")
                val lng = c.argument<Double>("lng")
                val texto = c.argument<String>("texto")!!
                geocodificar(r, { g ->
                    if (lat != null && lng != null) {
                        g.getFromLocationName(texto, 5, lat - RAIO, lng - RAIO, lat + RAIO, lng + RAIO)
                    } else {
                        g.getFromLocationName(texto, 5, -34.0, -74.0, 5.5, -34.0)
                    }
                }) { it }
            }
            "enderecoDe" -> geocodificar(r, { g ->
                g.getFromLocation(c.argument<Double>("lat")!!, c.argument<Double>("lng")!!, 1)
            }) { it.firstOrNull() }
            "ouvir" -> ouvir(r)
            "recursos" -> r.success(
                mapOf(
                    "maps" to Navegacao.instalado(this, Navegacao.MAPS),
                    "waze" to Navegacao.instalado(this, Navegacao.WAZE),
                    "bolha" to Settings.canDrawOverlays(this),
                )
            )
            "pedirBolha" -> {
                try {
                    startActivity(
                        Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:$packageName"))
                    )
                    r.success(null)
                } catch (e: Exception) {
                    r.error("bolha", e.message, null)
                }
            }
            "navegar" -> {
                val fila = Fila.salvar(this, c.arguments as String)
                val abriu = fila.atual?.let { Navegacao.abrir(this, it, fila) } ?: false
                if (abriu && Settings.canDrawOverlays(this)) BolhaService.iniciar(this)
                // Com o Maps em miniatura, o primeiro pedido só fecha a miniatura.
                if (abriu) principal.postDelayed({
                    if (hasWindowFocus()) fila.atual?.let { Navegacao.abrir(this, it, fila) }
                }, 1500)
                r.success(abriu)
            }
            "atualizarFila" -> {
                Fila.salvar(this, c.arguments as String)
                BolhaService.ativo?.recarregar()
                r.success(null)
            }
            "marcadas" -> r.success(Fila.retirarMarcadas(this))
            "versao" -> {
                val info = packageManager.getPackageInfo(packageName, 0)
                r.success(
                    mapOf(
                        "nome" to info.versionName,
                        // O Flutter soma 1000 x ABI ao código em cada APK separado.
                        "codigo" to (PackageInfoCompat.getLongVersionCode(info) % 1000).toInt(),
                        "abi" to abiInstalada(),
                    )
                )
            }
            "arquivoAtualizacao" -> {
                val pasta = File(cacheDir, "atualizacao").apply { mkdirs() }
                r.success(File(pasta, "RotaCerta.apk").path)
            }
            "instalar" -> instalar(c.argument<String>("arquivo")!!, c.argument<String>("sha256")!!, r)
            "compartilhado" -> {
                r.success(compartilhado)
                compartilhado = null
            }
            else -> r.notImplemented()
        }
    }

    private fun abiInstalada(): String {
        val pasta = applicationInfo.nativeLibraryDir.substringAfterLast('/')
        return when (pasta) {
            "arm64" -> "arm64-v8a"
            "arm" -> "armeabi-v7a"
            else -> pasta
        }
    }

    private fun instalar(caminho: String, sha256: String, r: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT >= 26 && !packageManager.canRequestPackageInstalls()) {
            try {
                startActivity(
                    Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName"))
                )
                r.success("permissao")
            } catch (e: Exception) {
                r.error("instalar", e.message, null)
            }
            return
        }
        tarefas.execute {
            try {
                val apk = File(caminho)
                val soma = MessageDigest.getInstance("SHA-256")
                apk.inputStream().use { e ->
                    val b = ByteArray(1 shl 16)
                    while (true) {
                        val n = e.read(b)
                        if (n < 0) break
                        soma.update(b, 0, n)
                    }
                }
                val confere = soma.digest().joinToString("") { "%02x".format(it) }
                    .equals(sha256, ignoreCase = true)
                principal.post {
                    if (!confere) return@post r.success("corrompido")
                    try {
                        val uri = FileProvider.getUriForFile(this, "$packageName.arquivos", apk)
                        startActivity(
                            Intent(Intent.ACTION_VIEW)
                                .setDataAndType(uri, "application/vnd.android.package-archive")
                                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        )
                        r.success("ok")
                    } catch (e: Exception) {
                        r.error("instalar", e.message, null)
                    }
                }
            } catch (e: Exception) {
                principal.post { r.error("instalar", e.message, null) }
            }
        }
    }

    /** O Geocoder usa a base de endereços do Google pelo Play Services, sem chave. */
    private fun geocodificar(
        r: MethodChannel.Result,
        consulta: (Geocoder) -> List<Address>?,
        saida: (List<Map<String, Any?>>) -> Any?,
    ) {
        tarefas.execute {
            try {
                val lista = consulta(Geocoder(this, brasil)).orEmpty()
                    .filter { it.countryCode == "BR" && it.hasLatitude() }
                    .map(::enderecoParaMapa)
                principal.post { r.success(saida(lista)) }
            } catch (e: Exception) {
                principal.post { r.error("geocoder", e.message, null) }
            }
        }
    }

    private fun enderecoParaMapa(a: Address) = mapOf(
        "lat" to a.latitude,
        "lng" to a.longitude,
        "rua" to a.thoroughfare,
        "numero" to a.subThoroughfare,
        "nome" to a.featureName,
        "bairro" to a.subLocality,
        "cidade" to (a.subAdminArea ?: a.locality),
        "uf" to a.adminArea,
    )

    private fun ouvir(r: MethodChannel.Result) {
        if (esperaVoz != null) return r.success(null)
        esperaVoz = r
        val i = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
            .putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
            .putExtra(RecognizerIntent.EXTRA_LANGUAGE, "pt-BR")
            .putExtra(RecognizerIntent.EXTRA_PROMPT, "Fale o endereço com número e bairro")
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(i, PEDIDO_VOZ)
        } catch (e: Exception) {
            esperaVoz = null
            r.error("voz", e.message, null)
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == PEDIDO_VOZ) {
            val texto = data?.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS)?.firstOrNull()
            esperaVoz?.success(if (resultCode == Activity.RESULT_OK) texto else null)
            esperaVoz = null
            return
        }
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        lerCompartilhado(intent)?.let { canal.invokeMethod("compartilhado", it) }
    }

    private fun lerCompartilhado(i: Intent?): String? = when {
        i == null || i.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0 -> null
        i.action == Intent.ACTION_SEND -> i.getStringExtra(Intent.EXTRA_TEXT)
        i.action == Intent.ACTION_VIEW && i.scheme == "geo" -> i.dataString
        else -> null
    }

    override fun onStart() {
        super.onStart()
        BolhaService.appVisivel(true)
    }

    override fun onStop() {
        BolhaService.appVisivel(false)
        super.onStop()
    }

    override fun onDestroy() {
        tarefas.shutdown()
        super.onDestroy()
    }

    private companion object {
        const val PEDIDO_VOZ = 41
        /** Área em volta do entregador, em graus (cerca de 65 km). */
        const val RAIO = 0.6
    }
}
