package android.os;
/** Compatibility identifier, not a Windows user SID or security decision. */
public final class Process {
  public static int myUid() { return 99001; }
  public static int myPid() { return (int) ProcessHandle.current().pid(); }
}
