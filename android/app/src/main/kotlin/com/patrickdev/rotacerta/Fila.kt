package com.patrickdev.rotacerta

import android.content.Context
import android.content.Intent
import android.net.Uri
import org.json.JSONArray
import org.json.JSONObject

data class Item(
    val id: String,
    val titulo: String,
    val detalhe: String,
    val observacao: String,
    val lat: Double,
    val lng: Double,
)

/** Paradas pendentes, na ordem. Fica gravada para sobreviver ao app fechado. */
class Fila(val app: String, val moto: Boolean, val feitas: Int, val itens: List<Item>) {
    val atual get() = itens.firstOrNull()
    val total get() = feitas + itens.size

    private fun json() = JSONObject()
        .put("app", app).put("moto", moto).put("feitas", feitas)
        .put("itens", JSONArray(itens.map {
            JSONObject().put("id", it.id).put("titulo", it.titulo).put("detalhe", it.detalhe)
                .put("obs", it.observacao).put("lat", it.lat).put("lng", it.lng)
        })).toString()

    /** Marca a parada atual e devolve a fila sem ela. */
    fun marcar(ctx: Context, situacao: String): Fila {
        val feita = atual ?: return this
        val p = prefs(ctx)
        val marcadas = JSONObject(p.getString("marcadas", "{}")!!).put(feita.id, situacao)
        val nova = Fila(app, moto, feitas + 1, itens.drop(1))
        p.edit().putString("marcadas", marcadas.toString()).putString("fila", nova.json()).commit()
        return nova
    }

    companion object {
        private fun prefs(ctx: Context) = ctx.getSharedPreferences("fila", Context.MODE_PRIVATE)

        fun salvar(ctx: Context, json: String): Fila {
            prefs(ctx).edit().putString("fila", json).commit()
            return ler(json)
        }

        fun carregar(ctx: Context) = ler(prefs(ctx).getString("fila", null) ?: "{}")

        fun retirarMarcadas(ctx: Context): Map<String, String> {
            val j = JSONObject(prefs(ctx).getString("marcadas", "{}")!!)
            prefs(ctx).edit().remove("marcadas").commit()
            return j.keys().asSequence().associateWith { j.getString(it) }
        }

        private fun ler(json: String): Fila {
            val j = JSONObject(json)
            val l = j.optJSONArray("itens") ?: JSONArray()
            return Fila(j.optString("app", "maps"), j.optBoolean("moto"), j.optInt("feitas"),
                (0 until l.length()).map {
                    val o = l.getJSONObject(it)
                    Item(o.getString("id"), o.getString("titulo"), o.optString("detalhe"),
                        o.optString("obs"), o.getDouble("lat"), o.getDouble("lng"))
                })
        }
    }
}

object Navegacao {
    const val MAPS = "com.google.android.apps.maps"
    const val WAZE = "com.waze"

    fun instalado(ctx: Context, pacote: String) =
        ctx.packageManager.getLaunchIntentForPackage(pacote) != null

    /** Abre a navegação curva a curva direto na parada, já iniciada. */
    fun abrir(ctx: Context, p: Item, fila: Fila): Boolean {
        val maps = Intent(
            Intent.ACTION_VIEW,
            Uri.parse("google.navigation:q=${p.lat},${p.lng}&mode=${if (fila.moto) "l" else "d"}")
        ).setPackage(MAPS)
            // Sem isto o Maps pergunta se pode sair da navegação anterior.
            .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TASK)
        val waze = Intent(
            Intent.ACTION_VIEW,
            Uri.parse("https://waze.com/ul?ll=${p.lat}%2C${p.lng}&navigate=yes")
        ).setPackage(WAZE)
        val qualquer = Intent(Intent.ACTION_VIEW, Uri.parse("geo:${p.lat},${p.lng}?q=${p.lat},${p.lng}"))
        val ordem = if (fila.app == "waze") listOf(waze, maps, qualquer) else listOf(maps, waze, qualquer)
        for (i in ordem) {
            try {
                ctx.startActivity(i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                return true
            } catch (_: Exception) {
                // App não instalado: tenta o próximo.
            }
        }
        return false
    }
}
