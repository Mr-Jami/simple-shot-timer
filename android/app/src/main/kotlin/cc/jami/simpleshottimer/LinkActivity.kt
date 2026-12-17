// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

package cc.jami.simpleshottimer

import android.app.Activity
import android.content.Intent
import android.os.Bundle

/**
 * Where a link to a shared drill comes in (issue #92). It shows nothing: it
 * passes the link on to [MainActivity] and is gone.
 *
 * Why the link does not go to MainActivity itself: Android puts an activity
 * that another app starts into that app's task, unless the launch mode
 * forbids it. With MainActivity's singleTop, a link tapped in a chat app
 * would run a second copy of the app there, with its own timer. singleTask
 * forbids that, but then a tap on the app's icon closes whatever is open
 * above the app: a file picker, the privacy page, a permission prompt.
 *
 * So this activity takes the link, wherever it is started, and starts
 * MainActivity the way the app's icon does: in the app's own task, as its
 * one instance (singleTop takes the start as a new intent when it runs).
 * CLEAR_TOP closes what is open above it, because the preview has to be
 * seen. Only a link does that; the icon does not.
 *
 * The link travels as an extra, not as the intent's address. The intent
 * that starts a task stays its mark: a task started with an address is not
 * the one the app's icon asks for, and a tap on the icon then puts a second
 * MainActivity on top of it when something else is open above the first.
 */
class LinkActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val open = Intent(Intent.ACTION_MAIN)
            .addCategory(Intent.CATEGORY_LAUNCHER)
            .setClass(this, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            .putExtra(MainActivity.EXTRA_LINK, intent?.dataString)
        startActivity(open)
        finish()
    }
}
