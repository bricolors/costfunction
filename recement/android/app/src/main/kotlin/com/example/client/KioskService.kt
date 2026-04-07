package com.example.client

import android.app.Service
import android.content.Intent
import android.os.IBinder

class KioskService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        return START_STICKY
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        // 사용자가 최근 앱(Recents)에서 앱을 스와이프하여 지웠을 때 동작합니다.
        // 즉시 앱을 다시 실행하여 앱이 항상 켜져 있게 합니다.
        val i = Intent(applicationContext, MainActivity::class.java)
        i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        startActivity(i)
        super.onTaskRemoved(rootIntent)
    }
}
