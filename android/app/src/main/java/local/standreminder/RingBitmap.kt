package local.standreminder

import android.graphics.Bitmap
import android.graphics.BlurMaskFilter
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.SweepGradient

val RING_STAND = intArrayOf(Color.parseColor("#00F5A0"), Color.parseColor("#00D1FF"))
val RING_SIT = intArrayOf(Color.parseColor("#FFBD33"), Color.parseColor("#FF4D8D"))
val RING_IDLE = intArrayOf(Color.parseColor("#6B7BFF"), Color.parseColor("#A66BFF"))

private const val SIZE = 400
private const val STROKE = 34f

/** Ring progres dengan gradasi dan cahaya. RemoteViews tidak bisa menggambar ini sendiri, jadi dibuat sebagai gambar. */
fun drawRing(progress: Float, colors: IntArray): Bitmap {
    val bitmap = Bitmap.createBitmap(SIZE, SIZE, Bitmap.Config.ARGB_8888)
    val canvas = Canvas(bitmap)
    val center = SIZE / 2f
    val margin = STROKE * 1.4f // ruang untuk cahaya di luar ring
    val bounds = RectF(margin, margin, SIZE - margin, SIZE - margin)

    val track = Paint(Paint.ANTI_ALIAS_FLAG)
    track.style = Paint.Style.STROKE
    track.strokeWidth = STROKE
    track.color = Color.argb(28, 255, 255, 255)
    canvas.drawOval(bounds, track)

    if (progress <= 0f) return bitmap
    val shownProgress = progress.coerceIn(0.02f, 1f)
    val sweep = 360f * shownProgress

    val arc = Paint(Paint.ANTI_ALIAS_FLAG)
    arc.style = Paint.Style.STROKE
    arc.strokeWidth = STROKE
    arc.strokeCap = Paint.Cap.ROUND
    arc.shader = SweepGradient(center, center, colors, floatArrayOf(0f, shownProgress))

    val glow = Paint(arc)
    glow.strokeWidth = STROKE + 10f
    glow.alpha = 170
    glow.maskFilter = BlurMaskFilter(22f, BlurMaskFilter.Blur.NORMAL)

    canvas.save()
    canvas.rotate(-90f, center, center) // mulai dari jam 12
    canvas.drawArc(bounds, 0f, sweep, false, glow)
    canvas.drawArc(bounds, 0f, sweep, false, arc)
    canvas.restore()
    return bitmap
}
