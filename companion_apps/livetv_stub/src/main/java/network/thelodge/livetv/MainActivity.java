/*
 * Lodge Live TV stub launcher (#4848).
 *
 * LTvLauncher's app-grid tiles are each bound to one real installed package;
 * it has no "alias" or "web bookmark" tile concept, and #4849 found no deep
 * link into Moonfin's live-TV guide survives (4 URI forms tried, none left
 * Moonfin's Home screen). This activity exists only so "Live TV" can be a
 * distinct tile per Hannibal's ruling: it opens Moonfin — the card's own
 * stated fallback for when a deep link isn't buildable — and finishes
 * immediately, never leaving a window of its own on screen.
 */
package network.thelodge.livetv;

import android.app.Activity;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.os.Bundle;
import android.widget.Toast;

public class MainActivity extends Activity {
    private static final String MOONFIN_PACKAGE = "org.moonfin.androidtv";

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);

        PackageManager pm = getPackageManager();
        Intent intent = pm.getLeanbackLaunchIntentForPackage(MOONFIN_PACKAGE);
        if (intent == null) {
            intent = pm.getLaunchIntentForPackage(MOONFIN_PACKAGE);
        }

        if (intent != null) {
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
            startActivity(intent);
        } else {
            Toast.makeText(this, "Moonfin is not installed", Toast.LENGTH_LONG).show();
        }
        finish();
    }
}
