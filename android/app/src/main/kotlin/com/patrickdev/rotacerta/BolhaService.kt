package com.patrickdev.rotacerta

import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.PixelFormat
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.IBinder
import android.provider.Settings
import android.text.TextUtils
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.ViewConfiguration
import android.view.WindowManager
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import androidx.core.app.NotificationCompat
import kotlin.math.abs

/**
 * Bolha sobre o Maps ou o Waze: marca a entrega e já abre a próxima parada,
 * sem voltar para o app.
 */
class BolhaService : Service() {
    private lateinit var janelas: WindowManager
    private lateinit var posicao: WindowManager.LayoutParams
    private var raiz: LinearLayout? = null
    private var aberta = false
    private var fila = Fila("maps", false, 0, emptyList())

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        janelas = getSystemService(WindowManager::class.java)
        posicao = WindowManager.LayoutParams(
            WindowManager.LayoutParams.WRAP_CONTENT, WindowManager.LayoutParams.WRAP_CONTENT,
            if (Build.VERSION.SDK_INT >= 26) WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
            else @Suppress("DEPRECATION") WindowManager.LayoutParams.TYPE_PHONE,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE, PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.TOP or Gravity.END
            x = dp(12)
            y = resources.displayMetrics.heightPixels * 2 / 5
        }
        ativo = this
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val n = notificacao()
        if (Build.VERSION.SDK_INT >= 34) {
            startForeground(1, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
        } else {
            startForeground(1, n)
        }
        if (intent?.action == FECHAR || !Settings.canDrawOverlays(this)) {
            stopSelf()
            return START_NOT_STICKY
        }
        aberta = false
        recarregar()
        return START_STICKY
    }

    override fun onDestroy() {
        ativo = null
        raiz?.let { janelas.removeView(it) }
        raiz = null
        super.onDestroy()
    }

    fun recarregar() {
        fila = Fila.carregar(this)
        if (fila.atual == null) stopSelf() else desenhar()
    }

    private fun marcar(situacao: String) {
        fila = fila.marcar(this, situacao)
        val proxima = fila.atual
        if (proxima != null) {
            aberta = false
            desenhar()
            Navegacao.abrir(this, proxima, fila)
        } else {
            abrirApp()
            stopSelf()
        }
    }

    private fun abrirApp() = startActivity(
        Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    )

    // ---- Desenho ----

    private fun dp(v: Int) = (v * resources.displayMetrics.density).toInt()

    private fun fundo(cor: Int, raio: Int) = GradientDrawable().apply {
        setColor(cor)
        cornerRadius = dp(raio).toFloat()
    }

    private fun texto(t: String, tam: Float, cor: Int, negrito: Boolean = false) = TextView(this).apply {
        text = t
        textSize = tam
        setTextColor(cor)
        if (negrito) typeface = Typeface.create("sans-serif-medium", Typeface.BOLD)
    }

    private fun icone(res: Int, cor: Int, tam: Int = 20) = ImageView(this).apply {
        setImageResource(res)
        setColorFilter(cor)
        layoutParams = LinearLayout.LayoutParams(dp(tam), dp(tam))
    }

    private fun desenhar() {
        val nova = raiz == null
        val v = raiz ?: LinearLayout(this).also { raiz = it }
        v.removeAllViews()
        v.elevation = dp(6).toFloat()
        v.visibility = if (appNaFrente) View.GONE else View.VISIBLE
        if (aberta) desenharAberta(v) else desenharFechada(v)
        if (nova) janelas.addView(v, posicao) else janelas.updateViewLayout(v, posicao)
    }

    private fun desenharFechada(v: LinearLayout) {
        v.orientation = LinearLayout.HORIZONTAL
        v.gravity = Gravity.CENTER_VERTICAL
        v.background = fundo(AMARELO, 28)
        v.setPadding(dp(14), dp(14), dp(16), dp(14))
        v.addView(icone(R.drawable.ic_check, TINTA, 24))
        v.addView(texto("${fila.feitas + 1}/${fila.total}", 17f, TINTA, true).apply {
            setPadding(dp(8), 0, 0, 0)
        })
        v.contentDescription = "Parada ${fila.feitas + 1} de ${fila.total}. Abrir opções"
        arrastavel(v) { aberta = true; desenhar() }
    }

    private fun desenharAberta(v: LinearLayout) {
        val p = fila.atual ?: return
        val largura = dp(272)
        v.orientation = LinearLayout.VERTICAL
        v.gravity = Gravity.START
        v.background = fundo(TINTA, 20)
        v.setPadding(dp(16), dp(8), dp(16), dp(16))
        v.contentDescription = null

        val topo = LinearLayout(this).apply { gravity = Gravity.CENTER_VERTICAL }
        topo.addView(texto("Parada ${fila.feitas + 1} de ${fila.total}", 13f, AMARELO, true),
            LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f))
        topo.addView(icone(R.drawable.ic_x, CINZA, 44).apply {
            setPadding(dp(12), dp(12), dp(12), dp(12))
            contentDescription = "Recolher"
            setOnClickListener { aberta = false; desenhar() }
        })
        v.addView(topo, LinearLayout.LayoutParams(largura, LinearLayout.LayoutParams.WRAP_CONTENT))

        v.addView(texto(p.titulo, 18f, BRANCO, true).apply {
            maxLines = 2; ellipsize = TextUtils.TruncateAt.END; maxWidth = largura
        })
        for ((t, cor) in listOf(p.detalhe to CINZA, p.observacao to AMARELO)) {
            if (t.isNotEmpty()) v.addView(texto(t, 14f, cor).apply {
                maxLines = 5; ellipsize = TextUtils.TruncateAt.END; maxWidth = largura
                setPadding(0, dp(3), 0, 0)
            })
        }
        val ultima = fila.itens.size == 1
        v.addView(botao(R.drawable.ic_check, if (ultima) "Entregue, encerrar rota" else "Entregue, ir para a próxima",
            AMARELO, TINTA, 14) { marcar("entregue") })
        v.addView(botao(R.drawable.ic_x, "Não entregue", 0xFF33393F.toInt(), BRANCO, 8) { marcar("falhou") })
        arrastavel(v) {}
    }

    private fun botao(res: Int, t: String, fundo: Int, cor: Int, margem: Int, acao: () -> Unit) =
        LinearLayout(this).apply {
            gravity = Gravity.CENTER
            background = fundo(fundo, 12)
            addView(icone(res, cor))
            addView(texto(t, 15f, cor, true).apply { setPadding(dp(8), 0, 0, 0) })
            contentDescription = t
            setOnClickListener { acao() }
            layoutParams = LinearLayout.LayoutParams(dp(272), dp(50)).apply { topMargin = dp(margem) }
        }

    @SuppressLint("ClickableViewAccessibility")
    private fun arrastavel(v: View, aoTocar: () -> Unit) {
        val folga = ViewConfiguration.get(this).scaledTouchSlop
        var x0 = 0f
        var y0 = 0f
        var px = 0
        var py = 0
        var moveu = false
        v.setOnClickListener { aoTocar() }
        v.setOnTouchListener { _, e ->
            when (e.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    x0 = e.rawX; y0 = e.rawY; px = posicao.x; py = posicao.y; moveu = false
                }
                MotionEvent.ACTION_MOVE -> {
                    val dx = e.rawX - x0
                    val dy = e.rawY - y0
                    if (abs(dx) > folga || abs(dy) > folga) moveu = true
                    if (moveu) {
                        posicao.x = (px - dx).toInt().coerceAtLeast(0)
                        posicao.y = (py + dy).toInt().coerceAtLeast(0)
                        janelas.updateViewLayout(v, posicao)
                    }
                }
                MotionEvent.ACTION_UP -> if (!moveu) v.performClick()
            }
            true
        }
    }

    private fun notificacao(): Notification {
        val gerente = getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= 26) {
            gerente.createNotificationChannel(
                NotificationChannel("rota", "Rota em andamento", NotificationManager.IMPORTANCE_LOW)
            )
        }
        val abrir = PendingIntent.getActivity(this, 0, Intent(this, MainActivity::class.java),
            PendingIntent.FLAG_IMMUTABLE)
        val fechar = PendingIntent.getService(this, 1,
            Intent(this, BolhaService::class.java).setAction(FECHAR), PendingIntent.FLAG_IMMUTABLE)
        return NotificationCompat.Builder(this, "rota")
            .setSmallIcon(R.drawable.ic_check)
            .setContentTitle("Rota em andamento")
            .setContentText("Use a bolha para marcar a entrega e seguir.")
            .setContentIntent(abrir)
            .addAction(0, "Fechar bolha", fechar)
            .setOngoing(true)
            .build()
    }

    companion object {
        private const val FECHAR = "fechar"
        private const val TINTA = 0xFF1C2126.toInt()
        private const val AMARELO = 0xFFFFC52E.toInt()
        private const val BRANCO = 0xFFFFFFFF.toInt()
        private const val CINZA = 0xFFB4BCC4.toInt()

        /** O serviço em execução, se houver. Limpo em onDestroy. */
        @SuppressLint("StaticFieldLeak")
        var ativo: BolhaService? = null
            private set
        private var appNaFrente = true

        fun iniciar(ctx: Context) {
            val i = Intent(ctx, BolhaService::class.java)
            if (Build.VERSION.SDK_INT >= 26) ctx.startForegroundService(i) else ctx.startService(i)
        }

        fun appVisivel(sim: Boolean) {
            appNaFrente = sim
            ativo?.raiz?.visibility = if (sim) View.GONE else View.VISIBLE
        }
    }
}
