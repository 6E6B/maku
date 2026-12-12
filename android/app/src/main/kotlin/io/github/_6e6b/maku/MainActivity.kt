package io.github._6e6b.maku

import android.app.PendingIntent
import android.app.PictureInPictureParams
import android.app.RemoteAction
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ActivityInfo
import android.content.pm.PackageManager
import android.content.pm.ResolveInfo
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Rect
import android.graphics.drawable.Icon
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaMetadata
import android.media.session.MediaSession
import android.media.session.PlaybackState
import android.net.Uri
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Parcelable
import android.util.Rational
import android.view.Surface
import android.view.SurfaceView
import android.view.View
import android.view.ViewGroup
import android.view.WindowInsets
import android.view.WindowInsetsController
import android.view.WindowManager
import androidx.annotation.RequiresApi
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.net.URL
import kotlin.math.roundToInt

class MainActivity : FlutterActivity() {
    private lateinit var playback: MethodChannel
    private lateinit var external: MethodChannel
    private val audio by lazy { getSystemService(AudioManager::class.java) }
    private var session: MediaSession? = null
    private var focusRequest: AudioFocusRequest? = null
    private var hasFocus = false
    private var active = false
    private var playing = false
    private val pipSupported by lazy {
        Build.VERSION.SDK_INT >= 26 && packageManager.hasSystemFeature(PackageManager.FEATURE_PICTURE_IN_PICTURE)
    }
    private var canPip = false
    private var previousOrientation = ActivityInfo.SCREEN_ORIENTATION_UNSPECIFIED
    private var metadataKey: Pair<String, String?>? = null
    private var artworkUrl: String? = null
    private var artwork: Bitmap? = null
    private var wantedRate = 0f
    // The full player (landscape, no system bars) or the miniplayer over the app.
    private var expanded = true
    private var aspect = 16f / 9f
    private var pipKey: Triple<Boolean, Float, Boolean>? = null
    private var stopped = false

    private fun action(name: String, value: Any? = null) {
        if (::playback.isInitialized) playback.invokeMethod(name, value)
    }

    private val focusListener = AudioManager.OnAudioFocusChangeListener { change ->
        if (change < 0) action("pause")
    }
    private val noisy = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            if (intent.action == AudioManager.ACTION_AUDIO_BECOMING_NOISY) action("pause")
        }
    }

    // The buttons in the picture-in-picture window.
    private val pipButtons = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            when (intent.getIntExtra(PIP_BUTTON, -1)) {
                PIP_BACK -> action("seekRelative", -10_000)
                PIP_TOGGLE -> action("toggle")
                PIP_FORWARD -> action("seekRelative", 10_000)
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        playback = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "maku/playback")
        playback.setMethodCallHandler { call, result ->
            when (call.method) {
                "enter" -> enterPlayback()
                "update" -> updatePlayback(call)
                "leave" -> leavePlayback()
                "expanded" -> setExpanded(call.arguments == true)
                "pip" -> if (Build.VERSION.SDK_INT >= 26 && active && pipSupported && !isInPictureInPictureMode) {
                    runCatching { enterPictureInPictureMode(pipParams()) }
                }
                "brightness" -> window.attributes = window.attributes.apply {
                    screenBrightness = (call.arguments as Number).toFloat()
                }
                else -> {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
            }
            result.success(null)
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "maku/cast").setMethodCallHandler { call, result ->
            when (call.method) {
                "multicast" -> {
                    multicast(call.arguments == true)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        external = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "maku/external")
        external.setMethodCallHandler { call, result ->
            when (call.method) {
                "players" -> result.success(videoPlayers())
                "open" -> try {
                    openExternal(call)
                    result.success(null)
                } catch (e: Exception) {
                    result.error("unavailable", e.message, null)
                }
                else -> result.notImplemented()
            }
        }
    }

    // Other apps that play a video link.
    private fun videoPlayers(): List<Map<String, String>> {
        val probe = Intent(Intent.ACTION_VIEW).setDataAndType(Uri.parse("https://example.com/video.mkv"), "video/*")
        @Suppress("DEPRECATION")
        val found: List<ResolveInfo> = if (Build.VERSION.SDK_INT >= 33) {
            packageManager.queryIntentActivities(probe, PackageManager.ResolveInfoFlags.of(PackageManager.MATCH_DEFAULT_ONLY.toLong()))
        } else packageManager.queryIntentActivities(probe, PackageManager.MATCH_DEFAULT_ONLY)
        return found.map { it.activityInfo.packageName to it.loadLabel(packageManager).toString() }
            .filter { it.first != packageName }
            .distinctBy { it.first }
            .map { mapOf("package" to it.first, "label" to it.second) }
    }

    // Plays a link in another app, with the extras VLC, MX Player, Just Player
    // and mpv read. The result comes back in onActivityResult.
    private fun openExternal(call: MethodCall) {
        val url = call.argument<String>("url") ?: throw IllegalArgumentException("No link")
        val target = call.argument<String>("package")
        val title = call.argument<String>("title")
        val position = call.argument<Number>("position")?.toLong() ?: 0L
        val subtitles = call.argument<List<String>>("subtitles").orEmpty().map(Uri::parse)
        val names = call.argument<List<String>>("subtitleNames").orEmpty()
        val type = if (target == MPV) "video/any" else "video/*"
        val intent = Intent(Intent.ACTION_VIEW).setDataAndType(Uri.parse(url), type).apply {
            title?.let { putExtra("title", it) }
            if (position > 0) {
                // VLC reads a long; the others read an int.
                if (target == VLC) putExtra("position", position) else putExtra("position", position.toInt())
            } else if (target == VLC) putExtra("from_start", true)
            if (subtitles.isNotEmpty()) {
                putExtra("subs", subtitles.toTypedArray<Parcelable>())
                putExtra("subs.name", names.toTypedArray())
                if (target == VLC) putExtra("subtitles_location", subtitles.first().toString())
            }
            putExtra("return_result", true)
            when (target) {
                null -> {}
                // MX Player only answers an http link when the activity is named.
                MX_FREE -> setClassName(target, "com.mxtech.videoplayer.ad.ActivityScreen")
                MX_PRO -> setClassName(target, "com.mxtech.videoplayer.ActivityScreen")
                else -> setPackage(target)
            }
        }
        val launch = if (target == null) Intent.createChooser(intent, "Play with") else intent
        startActivityForResult(launch, EXTERNAL_REQUEST)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != EXTERNAL_REQUEST || !::external.isInitialized) return
        val extras = data?.extras
        @Suppress("DEPRECATION")
        fun number(key: String) = (extras?.get(key) as? Number)?.toLong()
        external.invokeMethod("result", mapOf(
            "resultCode" to resultCode,
            "action" to data?.action,
            "position" to number("position"),
            "duration" to number("duration"),
            "extra_position" to number("extra_position"),
            "extra_duration" to number("extra_duration"),
            "endBy" to extras?.getString("end_by"),
        ))
    }

    private fun enterPlayback() {
        if (active) {
            // A new title over the miniplayer opens in the full player.
            setExpanded(true)
            return
        }
        active = true
        expanded = true
        pipKey = null
        previousOrientation = requestedOrientation
        requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE
        immersive(true)
        val filter = IntentFilter(AudioManager.ACTION_AUDIO_BECOMING_NOISY)
        val buttons = IntentFilter(PIP_ACTION)
        if (Build.VERSION.SDK_INT >= 33) {
            registerReceiver(noisy, filter, Context.RECEIVER_NOT_EXPORTED)
            registerReceiver(pipButtons, buttons, Context.RECEIVER_NOT_EXPORTED)
        } else {
            registerReceiver(noisy, filter)
            registerReceiver(pipButtons, buttons)
        }
        session = MediaSession(this, "Maku").apply {
            setCallback(object : MediaSession.Callback() {
                override fun onPlay() = action("play")
                override fun onPause() = action("pause")
                override fun onStop() = action("pause")
                override fun onSkipToNext() = action("next")
                override fun onSeekTo(pos: Long) = action("seek", pos)
            })
            isActive = true
        }
    }

    private fun updatePlayback(call: MethodCall) {
        if (!active) return
        playing = call.argument<Boolean>("playing") == true
        // Casting: the TV plays, so no picture in picture, screen lock or audio focus here.
        val remote = call.argument<Boolean>("remote") == true
        val local = playing && !remote
        canPip = local && pipSupported
        if (local) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        else window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        audioFocus(local)
        call.argument<Number>("aspect")?.toFloat()?.takeIf { it.isFinite() && it > 0f }?.let {
            aspect = it.coerceIn(MIN_ASPECT, MAX_ASPECT)
        }
        updatePipParams()
        val title = call.argument<String>("title").orEmpty()
        val episode = call.argument<String>("episode")
        val duration = call.argument<Number>("duration")?.toLong() ?: 0L
        val position = call.argument<Number>("position")?.toLong() ?: 0L
        val url = call.argument<String>("artwork")
        if (metadataKey != (title to episode) || artworkUrl != url) {
            metadataKey = title to episode
            artworkUrl = url
            artwork = null
            if (url?.startsWith("https://") == true) fetchArtwork(url, title, episode, duration)
        }
        setMetadata(title, episode, duration)
        val actions = PlaybackState.ACTION_PLAY or PlaybackState.ACTION_PAUSE or PlaybackState.ACTION_PLAY_PAUSE or
            PlaybackState.ACTION_SEEK_TO or (if (call.argument<Boolean>("canNext") == true) PlaybackState.ACTION_SKIP_TO_NEXT else 0L)
        session?.setPlaybackState(PlaybackState.Builder().setActions(actions)
            .setState(if (playing) PlaybackState.STATE_PLAYING else PlaybackState.STATE_PAUSED,
                position, if (playing) 1f else 0f).build())
        wantedRate = if (playing) call.argument<Number>("fps")?.toFloat() ?: 0f else 0f
        applyFrameRate()
    }

    private fun setMetadata(title: String, episode: String?, duration: Long) {
        val data = MediaMetadata.Builder().putString(MediaMetadata.METADATA_KEY_TITLE, title)
            .putString(MediaMetadata.METADATA_KEY_DISPLAY_SUBTITLE, episode)
            .putLong(MediaMetadata.METADATA_KEY_DURATION, duration)
        artwork?.let { data.putBitmap(MediaMetadata.METADATA_KEY_ART, it) }
        session?.setMetadata(data.build())
    }

    private fun fetchArtwork(url: String, title: String, episode: String?, duration: Long) {
        Thread {
            val bitmap = runCatching {
                val connection = URL(url).openConnection().apply {
                    connectTimeout = 5000
                    readTimeout = 5000
                }
                connection.getInputStream().use {
                    BitmapFactory.decodeStream(it, null, BitmapFactory.Options().apply { inSampleSize = 2 })
                }
            }.getOrNull()
            runOnUiThread {
                if (active && artworkUrl == url && metadataKey == (title to episode)) {
                    artwork = bitmap
                    setMetadata(title, episode, duration)
                }
            }
        }.start()
    }

    @Suppress("DEPRECATION")
    private fun audioFocus(on: Boolean) {
        if (on && !hasFocus) {
            val granted = if (Build.VERSION.SDK_INT >= 26) {
                val request = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
                    .setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA)
                        .setContentType(AudioAttributes.CONTENT_TYPE_MOVIE).build())
                    .setOnAudioFocusChangeListener(focusListener).build()
                focusRequest = request
                audio.requestAudioFocus(request)
            } else audio.requestAudioFocus(focusListener, AudioManager.STREAM_MUSIC, AudioManager.AUDIOFOCUS_GAIN)
            hasFocus = granted == AudioManager.AUDIOFOCUS_REQUEST_GRANTED
            if (!hasFocus) action("pause")
        } else if (!on && hasFocus) {
            if (Build.VERSION.SDK_INT >= 26) focusRequest?.let { audio.abandonAudioFocusRequest(it) }
            else audio.abandonAudioFocus(focusListener)
            focusRequest = null
            hasFocus = false
        }
    }

    private fun applyFrameRate() {
        if (Build.VERSION.SDK_INT < 30) return
        fun findSurface(view: View): Surface? {
            if (view is SurfaceView && view.holder.surface.isValid) return view.holder.surface
            if (view is ViewGroup) for (i in 0 until view.childCount) findSurface(view.getChildAt(i))?.let { return it }
            return null
        }
        findSurface(window.decorView)?.let {
            runCatching { it.setFrameRate(wantedRate, Surface.FRAME_RATE_COMPATIBILITY_FIXED_SOURCE) }
        }
    }

    @Suppress("DEPRECATION")
    private fun immersive(enabled: Boolean) {
        if (Build.VERSION.SDK_INT >= 30) {
            window.insetsController?.let {
                it.systemBarsBehavior = WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
                if (enabled) it.hide(WindowInsets.Type.systemBars()) else it.show(WindowInsets.Type.systemBars())
            }
        } else {
            window.decorView.systemUiVisibility = if (enabled)
                (View.SYSTEM_UI_FLAG_FULLSCREEN or View.SYSTEM_UI_FLAG_HIDE_NAVIGATION or View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY)
            else 0
        }
    }

    // The full player fills the screen in landscape. The miniplayer sits over
    // the app, which goes back to its own orientation and system bars.
    private fun setExpanded(on: Boolean) {
        if (!active || expanded == on) return
        expanded = on
        requestedOrientation = if (on) ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE else previousOrientation
        if (!isInPictureInPictureMode) immersive(on)
        updatePipParams()
    }

    @RequiresApi(26)
    private fun pipParams(): PictureInPictureParams {
        val builder = PictureInPictureParams.Builder()
            .setAspectRatio(Rational((aspect * 1000).roundToInt(), 1000))
            .setActions(pipActions())
        // Where the picture is now, so the system can grow the window out of it.
        // The full player fits the video to the screen; the miniplayer is small
        // and moves, so the system animates from the whole window instead.
        if (expanded) {
            val view = window.decorView
            val width = view.width
            val height = view.height
            if (width > 0 && height > 0) {
                val fitWidth = minOf(width, (height * aspect).roundToInt())
                val fitHeight = minOf(height, (width / aspect).roundToInt())
                val left = (width - fitWidth) / 2
                val top = (height - fitHeight) / 2
                builder.setSourceRectHint(Rect(left, top, left + fitWidth, top + fitHeight))
            }
        }
        if (Build.VERSION.SDK_INT >= 31) {
            builder.setAutoEnterEnabled(canPip).setSeamlessResizeEnabled(false)
        }
        return builder.build()
    }

    @RequiresApi(26)
    private fun pipActions(): List<RemoteAction> {
        fun button(code: Int, icon: Int, title: String) = RemoteAction(
            Icon.createWithResource(this, icon), title, title,
            PendingIntent.getBroadcast(this, code, Intent(PIP_ACTION).setPackage(packageName).putExtra(PIP_BUTTON, code),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT))
        return listOf(
            button(PIP_BACK, android.R.drawable.ic_media_rew, "Back 10 seconds"),
            if (playing) button(PIP_TOGGLE, android.R.drawable.ic_media_pause, "Pause")
            else button(PIP_TOGGLE, android.R.drawable.ic_media_play, "Play"),
            button(PIP_FORWARD, android.R.drawable.ic_media_ff, "Forward 10 seconds"),
        )
    }

    // Only when something it shows changes: each call goes to the system.
    private fun updatePipParams() {
        if (Build.VERSION.SDK_INT < 26 || !pipSupported) return
        val key = Triple(playing, aspect, expanded)
        if (key == pipKey) return
        pipKey = key
        runCatching { setPictureInPictureParams(pipParams()) }
    }

    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        if (Build.VERSION.SDK_INT in 26..30 && canPip) {
            runCatching { enterPictureInPictureMode(pipParams()) }
        }
    }

    override fun onStart() {
        super.onStart()
        stopped = false
    }

    override fun onStop() {
        stopped = true
        super.onStop()
    }

    override fun onPictureInPictureModeChanged(inPip: Boolean, configuration: Configuration) {
        super.onPictureInPictureModeChanged(inPip, configuration)
        // Leaving picture in picture while stopped means the window was swiped
        // away; otherwise it was expanded back into the app.
        action(if (inPip) "pipEnter" else if (stopped) "pipDismiss" else "pipExit")
        if (active && !inPip) {
            if (!stopped) setExpanded(true)
            immersive(expanded)
            applyFrameRate()
        }
    }

    private fun leavePlayback() {
        if (!active) return
        active = false
        canPip = false
        playing = false
        pipKey = null
        if (Build.VERSION.SDK_INT >= 31 && pipSupported) {
            runCatching { setPictureInPictureParams(PictureInPictureParams.Builder().setAutoEnterEnabled(false).build()) }
        }
        wantedRate = 0f
        applyFrameRate()
        session?.release()
        session = null
        metadataKey = null
        artworkUrl = null
        artwork = null
        audioFocus(false)
        unregisterReceiver(noisy)
        unregisterReceiver(pipButtons)
        window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        window.attributes = window.attributes.apply { screenBrightness = -1f }
        if (expanded) {
            immersive(false)
            requestedOrientation = previousOrientation
        }
        expanded = true
    }

    /** Held while looking for TVs: Wi-Fi drops multicast to apps otherwise. */
    private var multicastLock: WifiManager.MulticastLock? = null

    private fun multicast(held: Boolean) {
        val lock = multicastLock ?: runCatching {
            (applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager)
                .createMulticastLock("maku-cast")
                .apply { setReferenceCounted(false) }
        }.getOrNull()?.also { multicastLock = it } ?: return
        runCatching { if (held) lock.acquire() else if (lock.isHeld) lock.release() }
    }

    override fun onDestroy() {
        multicast(false)
        leavePlayback()
        super.onDestroy()
    }

    private companion object {
        const val PIP_ACTION = "io.github._6e6b.maku.PIP_BUTTON"
        const val PIP_BUTTON = "button"
        const val PIP_BACK = 1
        const val PIP_TOGGLE = 2
        const val PIP_FORWARD = 3
        const val EXTERNAL_REQUEST = 4071
        const val VLC = "org.videolan.vlc"
        const val MPV = "is.xyz.mpv"
        const val MX_FREE = "com.mxtech.videoplayer.ad"
        const val MX_PRO = "com.mxtech.videoplayer.pro"
        // The system refuses anything outside 1:2.39 to 2.39:1.
        const val MIN_ASPECT = 0.42f
        const val MAX_ASPECT = 2.39f
    }
}
