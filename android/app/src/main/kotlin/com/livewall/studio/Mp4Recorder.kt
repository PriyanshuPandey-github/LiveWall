package com.livewall.studio

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaCodecList
import android.media.MediaFormat
import android.media.MediaMuxer
import java.io.File

/** Streams one YUV frame at a time; never retains the whole recording in RAM. */
class Mp4Recorder(private val file: File,private val width: Int,private val height: Int,private val fps: Int) {
    private val codec: MediaCodec
    private val muxer: MediaMuxer
    private val planar: Boolean
    private var started=false
    private var track=-1
    private var closed=false
    private var count=0
    init {
        require(width in 2..1080 && height in 2..2340 && width%2==0 && height%2==0 && fps in 1..60)
        val info = MediaCodecList(MediaCodecList.REGULAR_CODECS).codecInfos.firstOrNull { i ->
            i.isEncoder && i.supportedTypes.any { it.equals("video/avc",true) } && i.getCapabilitiesForType("video/avc").colorFormats.any { it==19 || it==21 }
        } ?: error("No compatible H.264 encoder on this device")
        planar=info.getCapabilitiesForType("video/avc").colorFormats.contains(MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420Planar)
        codec=MediaCodec.createByCodecName(info.name)
        val format=MediaFormat.createVideoFormat("video/avc",width,height).apply {
            setInteger(MediaFormat.KEY_COLOR_FORMAT,if(planar)19 else 21)
            setInteger(MediaFormat.KEY_BIT_RATE,2_500_000);setInteger(MediaFormat.KEY_FRAME_RATE,fps);setInteger(MediaFormat.KEY_I_FRAME_INTERVAL,1)
        }
        codec.configure(format,null,null,MediaCodec.CONFIGURE_FLAG_ENCODE);codec.start()
        muxer=MediaMuxer(file.path,MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
    }
    fun frame(png: ByteArray,index: Int) {
        check(!closed)
        val raw=BitmapFactory.decodeByteArray(png,0,png.size) ?: error("Invalid frame")
        val bitmap=if(raw.width==width && raw.height==height)raw else Bitmap.createScaledBitmap(raw,width,height,true)
        val pixels=IntArray(width*height);bitmap.getPixels(pixels,0,width,0,0,width,height)
        bitmap.recycle();if(bitmap!==raw)raw.recycle()
        val data=ByteArray(width*height*3/2);var yi=0;var ui=width*height;var vi=ui+width*height/4
        for(y in 0 until height)for(x in 0 until width) {
            val pixel=pixels[y*width+x];val r=(pixel shr 16)and 255;val g=(pixel shr 8)and 255;val b=pixel and 255
            data[yi++]=(((66*r+129*g+25*b+128)shr 8)+16).coerceIn(0,255).toByte()
            if(y%2==0 && x%2==0) {
                val u=(((-38*r-74*g+112*b+128)shr 8)+128).coerceIn(0,255).toByte()
                val v=(((112*r-94*g-18*b+128)shr 8)+128).coerceIn(0,255).toByte()
                if(planar){data[ui++]=u;data[vi++]=v}else{data[ui++]=u;data[ui++]=v}
            }
        }
        var input=codec.dequeueInputBuffer(10000)
        var attempts=0
        while(input<0 && attempts++<100){drain(false);input=codec.dequeueInputBuffer(10000)}
        check(input>=0){"Encoder input timed out"}
        codec.getInputBuffer(input)!!.apply{clear();put(data)}
        codec.queueInputBuffer(input,0,data.size,index*1_000_000L/fps,0);count=index+1;drain(false)
    }
    private fun drain(eos: Boolean) {
        val info=MediaCodec.BufferInfo();var retries=0
        while(true) {
            val output=codec.dequeueOutputBuffer(info,if(eos)10000 else 0)
            when {
                output==MediaCodec.INFO_OUTPUT_FORMAT_CHANGED->{check(!started);track=muxer.addTrack(codec.outputFormat);muxer.start();started=true}
                output>=0->{
                    val buffer=codec.getOutputBuffer(output)!!
                    if(info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG!=0)info.size=0
                    if(info.size>0){check(started);buffer.position(info.offset);buffer.limit(info.offset+info.size);muxer.writeSampleData(track,buffer,info)}
                    codec.releaseOutputBuffer(output,false)
                    if(info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM!=0)return
                }
                output==MediaCodec.INFO_TRY_AGAIN_LATER->{if(!eos)return;if(retries++>300)error("Encoder output timed out")}
            }
        }
    }
    fun finish() {
        if(closed)return
        var input=codec.dequeueInputBuffer(10000);var attempts=0
        while(input<0&&attempts++<100){drain(false);input=codec.dequeueInputBuffer(10000)}
        check(input>=0){"Cannot finish video"}
        codec.queueInputBuffer(input,0,0,count*1_000_000L/fps,MediaCodec.BUFFER_FLAG_END_OF_STREAM);drain(true)
        release()
    }
    private fun release(){closed=true;try{codec.stop()}finally{codec.release();try{if(started)muxer.stop()}finally{muxer.release()}}}
    fun cancel(){if(!closed){try{release()}finally{file.delete()}}}
}
