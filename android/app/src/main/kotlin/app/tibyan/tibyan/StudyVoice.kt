package app.tibyan.tibyan

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** One user-initiated request, with the Android recognition service. */
internal class StudyVoice(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "app.tibyan/study_voice")
    private val handler = Handler(Looper.getMainLooper())
    private val expire = Runnable { finish(error = "timeout") }
    private var result: MethodChannel.Result? = null
    private var recognizer: SpeechRecognizer? = null
    private var language = "ar-EG"

    init {
        channel.setMethodCallHandler { call, reply ->
            when {
                call.method == "cancel" -> {
                    finish()
                    reply.success(null)
                }
                call.method != "listen" -> reply.notImplemented()
                result != null -> reply.error("busy", null, null)
                else -> {
                    result = reply
                    language = call.arguments as? String ?: "ar-EG"
                    if (activity.checkSelfPermission(Manifest.permission.RECORD_AUDIO) ==
                        PackageManager.PERMISSION_GRANTED
                    ) {
                        start()
                    } else {
                        activity.requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), REQUEST)
                    }
                }
            }
        }
    }

    fun permissions(request: Int, granted: Boolean): Boolean {
        if (request != REQUEST) return false
        if (result != null) {
            if (granted) start() else finish(error = "permission")
        }
        return true
    }

    private fun start() {
        try {
            if (!SpeechRecognizer.isRecognitionAvailable(activity)) {
                finish(error = "unavailable")
                return
            }
            val service = SpeechRecognizer.createSpeechRecognizer(activity)
            recognizer = service
            service.setRecognitionListener(object : RecognitionListener {
                override fun onReadyForSpeech(params: Bundle?) = Unit
                override fun onBeginningOfSpeech() = Unit
                override fun onRmsChanged(rmsdB: Float) = Unit
                override fun onBufferReceived(buffer: ByteArray?) = Unit
                override fun onEndOfSpeech() = Unit
                override fun onPartialResults(partialResults: Bundle?) = Unit
                override fun onEvent(eventType: Int, params: Bundle?) = Unit
                override fun onError(error: Int) {
                    if (recognizer === service) finish(error = "recognition_$error")
                }
                override fun onResults(results: Bundle?) {
                    if (recognizer === service) {
                        finish(results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION))
                    }
                }
            })
            val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
                .putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                .putExtra(RecognizerIntent.EXTRA_LANGUAGE, language)
                .putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 3)
            handler.postDelayed(expire, 15000)
            service.startListening(intent)
        } catch (_: RuntimeException) {
            finish(error = "unavailable")
        }
    }

    private fun finish(words: List<String>? = null, error: String? = null) {
        val reply = result
        result = null
        handler.removeCallbacks(expire)
        val old = recognizer
        recognizer = null
        old?.destroy()
        if (error == null) reply?.success(words) else reply?.error(error, null, null)
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        finish()
    }

    companion object {
        // Its own code: 7302 is the location request, and sharing it ate
        // «حدّد موقعي»'s answer.
        const val REQUEST = 7303
    }
}
