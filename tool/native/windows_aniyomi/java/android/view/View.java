package android.view;
/** Type-only UI ABI; no desktop window or host application context. */
public class View {
  public View(android.content.Context context) { throw new UnsupportedOperationException("extension_ui_unavailable"); }
  public interface OnClickListener { void onClick(View view); }
}
