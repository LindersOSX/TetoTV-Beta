package android.util;
import java.util.LinkedHashMap;
import java.util.Map;
/** Invocation-local, bounded value cache. No disk or host cache capability. */
public class LruCache<K,V> {
  private final LinkedHashMap<K,V> values = new LinkedHashMap<>(16, .75f, true);
  private int maximum, size, hits, misses, creates, puts, evictions;
  public LruCache(int maxSize) { resize(maxSize); }
  public synchronized final V get(K key) {
    if (key == null) throw new NullPointerException();
    V value = values.get(key);
    if (value != null) { hits++; return value; }
    misses++;
    value = create(key);
    if (value != null) { creates++; put(key, value); }
    return value;
  }
  public synchronized final V put(K key, V value) {
    if (key == null || value == null) throw new NullPointerException();
    int weight = weight(key, value);
    if (weight > 16*1024*1024) throw new IllegalArgumentException();
    V previous = values.put(key, value); puts++; size += weight;
    if (previous != null) { size -= weight(key, previous); entryRemoved(false, key, previous, value); }
    trimToSize(maximum);
    return previous;
  }
  public synchronized final V remove(K key) {
    V value = values.remove(key);
    if (value != null) { size -= weight(key, value); entryRemoved(false, key, value, null); }
    return value;
  }
  public synchronized void trimToSize(int target) {
    while (!values.isEmpty() && (size > target || values.size() > 4096)) {
      Map.Entry<K,V> oldest = values.entrySet().iterator().next();
      K key = oldest.getKey(); V value = oldest.getValue();
      values.remove(key); size -= weight(key, value); evictions++;
      entryRemoved(true, key, value, null);
    }
  }
  public synchronized final void resize(int maxSize) {
    if (maxSize < 1 || maxSize > 16*1024*1024) throw new IllegalArgumentException();
    maximum = maxSize; trimToSize(maximum);
  }
  public final void evictAll() { trimToSize(-1); }
  public synchronized final int size() { return size; }
  public synchronized final int maxSize() { return maximum; }
  public synchronized final int hitCount() { return hits; }
  public synchronized final int missCount() { return misses; }
  public synchronized final int createCount() { return creates; }
  public synchronized final int putCount() { return puts; }
  public synchronized final int evictionCount() { return evictions; }
  public synchronized final Map<K,V> snapshot() { return new LinkedHashMap<>(values); }
  protected V create(K key) { return null; }
  protected int sizeOf(K key, V value) { return 1; }
  protected void entryRemoved(boolean evicted, K key, V oldValue, V newValue) {}
  private int weight(K key, V value) { int result = sizeOf(key, value); if (result < 0) throw new IllegalStateException(); return result; }
}
