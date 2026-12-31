package androidx.preference;
public class EditTextPreference extends DialogPreference {
  public EditTextPreference(android.content.Context context) { super(context); }
  public interface OnBindEditTextListener { void onBindEditText(android.widget.EditText view); }
}
