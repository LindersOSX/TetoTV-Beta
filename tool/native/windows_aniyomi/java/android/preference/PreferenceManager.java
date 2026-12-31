package android.preference;
/** Routes only to the shared invocation-local preference capability. */
public final class PreferenceManager {
  private PreferenceManager() {}
  public static android.content.SharedPreferences getDefaultSharedPreferences(android.content.Context context) {
    return context.getSharedPreferences(context.getPackageName() + "_preferences", android.content.Context.MODE_PRIVATE);
  }
}
