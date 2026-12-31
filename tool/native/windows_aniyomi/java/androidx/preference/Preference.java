package androidx.preference;
import android.content.Context;
/** Type-only preference ABI. Extension UI is never rendered in a worker. */
public class Preference implements Comparable<Preference> {
  public Preference(Context context) { throw new UnsupportedOperationException("extension_preference_ui_unavailable"); }
  public interface OnPreferenceChangeListener { boolean onPreferenceChange(Preference preference, Object value); }
  public interface OnPreferenceClickListener { boolean onPreferenceClick(Preference preference); }
  @Override public int compareTo(Preference other) { throw new UnsupportedOperationException(); }
}
