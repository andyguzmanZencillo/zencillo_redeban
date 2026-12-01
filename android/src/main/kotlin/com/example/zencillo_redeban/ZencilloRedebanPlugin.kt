package com.example.zencillo_redeban

import android.app.Activity
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.util.Log
import androidx.annotation.NonNull
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.MethodCallHandler
import io.flutter.plugin.common.MethodChannel.Result
import io.flutter.plugin.common.PluginRegistry
import org.json.JSONObject

/** ZencilloRedebanPlugin */
class ZencilloRedebanPlugin :
    FlutterPlugin,
    MethodCallHandler,
    ActivityAware,
    PluginRegistry.ActivityResultListener {

    private lateinit var channel: MethodChannel
    private lateinit var diagnosticChannel: EventChannel
    private var diagnosticEventSink: EventChannel.EventSink? = null
    private lateinit var context: Context
    private var activity: Activity? = null
    private var pendingResult: Result? = null

    companion object {
        private const val CHANNEL_NAME = "zencillo_redeban"
        private const val DIAGNOSTIC_CHANNEL_NAME = "zencillo_redeban/events"

        private const val CHANNEL_REDEBAN = 1001
        private const val CHANNEL_REDEBAN_ANULACION = 10011

        private const val REDEBAN_PACKAGE =
            "rbm.pax.wimobile.com.rbmappcomercioswm"

        private const val REDEBAN_ACTIVITY =
            "rbm.pax.wimobile.com.rbmappcomercios.features.mainmenu.ui.MainMenuActivity"
    }

    override fun onAttachedToEngine(flutterPluginBinding: FlutterPlugin.FlutterPluginBinding) {
        context = flutterPluginBinding.applicationContext
        channel = MethodChannel(flutterPluginBinding.binaryMessenger, CHANNEL_NAME)
        channel.setMethodCallHandler(this)
        diagnosticChannel = EventChannel(
            flutterPluginBinding.binaryMessenger,
            DIAGNOSTIC_CHANNEL_NAME
        )
        diagnosticChannel.setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                diagnosticEventSink = events
            }

            override fun onCancel(arguments: Any?) {
                diagnosticEventSink = null
            }
        })
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        diagnosticChannel.setStreamHandler(null)
        diagnosticEventSink = null
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activity = binding.activity
        binding.addActivityResultListener(this)
    }

    override fun onDetachedFromActivityForConfigChanges() {
        activity = null
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        activity = binding.activity
        binding.addActivityResultListener(this)
    }

    override fun onDetachedFromActivity() {
        activity = null
    }

    // Diagnostics contain metadata only, never raw payment payloads.
    private fun emitDiagnostic(message: String) {
        Log.d("RedebanDiagnostics", message)
        try {
            diagnosticEventSink?.success(message)
        } catch (_: Exception) {
            // A logging consumer must not interrupt a transaction.
        }
    }

    override fun onMethodCall(call: MethodCall, result: Result) {
        when (call.method) {
            "logDiagnostic" -> {
                call.arguments?.let { if (it is String) emitDiagnostic(it) }
                result.success(null)
            }
            "getPlatformVersion" -> {
                result.success("Android ${android.os.Build.VERSION.RELEASE}")
            }

            "isInstalled" -> {
                result.success(isPackageInstalled(REDEBAN_PACKAGE))
            }

            "redeban" -> {
                /*if (!isPackageInstalled(REDEBAN_PACKAGE)) {
                    result.error(
                        "Solicitud cancelada!",
                        "La Aplicación no se encuentra instalada.",
                        null
                    )
                    return
                }*/

                val amount = call.argument<String>("amount") ?: "0"
                val tax = call.argument<String>("tax") ?: "0"

                val amountInt = amount.toDoubleOrNull()?.toInt()
                val taxInt = tax.toDoubleOrNull()?.toInt()

                if (amountInt == null || taxInt == null) {
                    emitDiagnostic("source=android event=invalid_amount operation=compra")
                    result.error(
                        "INVALID_AMOUNT",
                        "Monto o impuesto inválido.",
                        null
                    )
                    return
                }

                pendingResult = result
                launchRedeban(
                    amountInt,
                    taxInt,
                    call.argument<Int>("inc"),
                    call.argument<Int>("montoBaseIva"),
                    call.argument<Int>("montoBaseInc"),
                    call.argument<Int>("baseDevolucion"),
                )
            }

            "redebanAnulacion" -> {
                /*if (!isPackageInstalled(REDEBAN_PACKAGE)) {
                    result.error(
                        "Solicitud cancelada!",
                        "La Aplicación no se encuentra instalada.",
                        null
                    )
                    return
                }*/

                pendingResult = result

                val numeroRecibo = call.argument<String>("numeroRecibo") ?: ""
                val claveSupervisor = call.argument<String>("claveSupervisor") ?: ""

                launchRedebanAnulacion(
                    numeroRecibo,
                    claveSupervisor
                )
            }

            else -> result.notImplemented()
        }
    }

    override fun onActivityResult(
        requestCode: Int,
        resultCode: Int,
        data: Intent?
    ): Boolean {
        when (requestCode) {
            CHANNEL_REDEBAN -> {
                try {
                    val output = data?.getStringExtra("data_output") ?: ""
                    emitDiagnostic("source=android event=intent_received operation=compra resultCode=$resultCode hasIntent=${data != null} length=${output.length}")
                    pendingResult?.success(output)
                } catch (e: Exception) {
                    emitDiagnostic("source=android event=intent_processing_error operation=compra")
                    pendingResult?.error("FAILED", "Error: ${e.message}", null)
                }
            }

            CHANNEL_REDEBAN_ANULACION -> {
                try {
                    val output = data?.getStringExtra("data_output") ?: ""
                    emitDiagnostic("source=android event=intent_received operation=anulacion resultCode=$resultCode hasIntent=${data != null} length=${output.length}")
                    pendingResult?.success(output)
                } catch (e: Exception) {
                    emitDiagnostic("source=android event=intent_processing_error operation=anulacion")
                    pendingResult?.error("FAILED", "Error: ${e.message}", null)
                }
            }

            else -> return false
        }

        pendingResult = null
        return true
    }

    private fun launchRedeban(
        amount: Int,
        iva: Int,
        inc: Int? = null,
        montoBaseIva: Int? = null,
        montoBaseInc: Int? = null,
        baseDevolucion: Int? = null,
    ) {
        val currentActivity = activity

        if (currentActivity == null) {
            emitDiagnostic("source=android event=no_activity operation=compra")
            pendingResult?.error("NO_ACTIVITY", "No hay Activity disponible.", null)
            pendingResult = null
            return
        }

        val subTotal = amount - iva

        val adjustedIva = if (iva <= 0) 0 else iva
        val adjustedSubtotal = if (iva <= 0) 0 else subTotal

        val saleJson = JSONObject()
        saleJson.put("TipoTransaccion", "1")

        val paramsJson = JSONObject()
        paramsJson.put("FlagConfirmacionValores", "1")
        paramsJson.put("Monto", amount)
        paramsJson.put("Iva", adjustedIva)
        paramsJson.put("Inc", inc ?: 0)
        paramsJson.put("Monto_base_iva", montoBaseIva ?: adjustedSubtotal)
        paramsJson.put("Monto_base_inc", montoBaseInc ?: 0)
        paramsJson.put("Base_devolucion", baseDevolucion ?: (montoBaseIva ?: adjustedSubtotal))

        saleJson.put("properties", paramsJson)

        val json = saleJson.toString()

        val component = ComponentName(
            REDEBAN_PACKAGE,
            REDEBAN_ACTIVITY
        )

        emitDiagnostic("source=android event=intent_sending operation=compra")

        val sendIntent = Intent(Intent.ACTION_SEND)
        sendIntent.component = component
        sendIntent.putExtra("data_input", json)
        sendIntent.putExtra("package", currentActivity.packageName)

        currentActivity.startActivityForResult(sendIntent, CHANNEL_REDEBAN)
    }

    private fun launchRedebanAnulacion(
        numeroRecibo: String,
        claveSupervisor: String
    ) {
        val currentActivity = activity

        if (currentActivity == null) {
            emitDiagnostic("source=android event=no_activity operation=anulacion")
            pendingResult?.error("NO_ACTIVITY", "No hay Activity disponible.", null)
            pendingResult = null
            return
        }

        val jsonSale = JSONObject()
        jsonSale.put("TipoTransaccion", "2")

        val jsonProperties = JSONObject()
        jsonProperties.put("Numero_recibo", numeroRecibo)
        jsonProperties.put("Clave_supervisor", claveSupervisor)

        jsonSale.put("properties", jsonProperties)

        val json = jsonSale.toString()

        val component = ComponentName(
            REDEBAN_PACKAGE,
            REDEBAN_ACTIVITY
        )

        emitDiagnostic("source=android event=intent_sending operation=anulacion")

        val sendIntent = Intent(Intent.ACTION_SEND)
        sendIntent.component = component
        sendIntent.putExtra("data_input", json)
        sendIntent.putExtra("package", currentActivity.packageName)

        currentActivity.startActivityForResult(
            sendIntent,
            CHANNEL_REDEBAN_ANULACION
        )
    }

    private fun isPackageInstalled(@NonNull packageName: String): Boolean {
        return try {
            context.packageManager.getApplicationInfo(packageName, 0)
            true
        } catch (e: PackageManager.NameNotFoundException) {
            false
        }
    }
}
