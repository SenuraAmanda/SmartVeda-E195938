package com.e195938.smartveda

import android.app.Activity
import android.os.Bundle
import android.widget.ScrollView
import android.widget.TextView

class HealthPrivacyActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        title = "SmartVeda — Step data"
        val text = TextView(this)
        val padding = (24 * resources.displayMetrics.density).toInt()
        text.setPadding(padding, padding, padding, padding)
        text.textSize = 18f
        text.text = """
            SmartVeda requests read-only access to your daily step count through Health Connect.

            Steps are displayed in the dashboard and used to estimate activity and distance. When you choose Save today's steps, the total is stored in your own SmartVeda account in Supabase. Step data is not included in the medicine reports shared with doctors.

            You can revoke access from Android Settings > Health Connect > App permissions. Revoking access does not delete previously saved step totals.

            This is a coursework prototype. Use test accounts and avoid entering sensitive medical information.
        """.trimIndent()
        val scroll = ScrollView(this)
        scroll.addView(text)
        setContentView(scroll)
    }
}
