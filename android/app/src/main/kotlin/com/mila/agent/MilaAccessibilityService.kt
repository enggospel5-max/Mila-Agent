package com.mila.agent

import android.accessibilityservice.AccessibilityService

class MilaAccessibilityService : AccessibilityService() {
    companion object { var current: MilaAccessibilityService? = null }
    override fun onServiceConnected() { super.onServiceConnected(); current = this }
    override fun onAccessibilityEvent(event: android.view.accessibility.AccessibilityEvent?) {}
    override fun onInterrupt() {}
    override fun onDestroy() { if (current === this) current = null; super.onDestroy() }
}
