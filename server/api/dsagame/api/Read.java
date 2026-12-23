package dsagame.api;

import java.util.List;
import java.util.Map;

/** Reads the state Map for Player and Unit; a key that isn't there reads as nothing. */
final class Read {
    private Read() {
    }

    static Object value(Map<String, Object> map, String key) {
        return map.containsKey(key) ? map.get(key) : null;
    }

    @SuppressWarnings("unchecked")
    static Map<String, Object> map(Object value) {
        return value instanceof Map ? (Map<String, Object>) value : null;
    }

    static Object[] list(Map<String, Object> map, String key) {
        Object value = value(map, key);
        return value instanceof List ? ((List<?>) value).toArray() : new Object[0];
    }

    static int number(Map<String, Object> map, String key) {
        Object value = value(map, key);
        return value instanceof Number ? ((Number) value).intValue() : 0;
    }

    static int[] numbers(Map<String, Object> map, String key) {
        Object[] items = list(map, key);
        int[] numbers = new int[items.length];
        for (int i = 0; i < items.length; i++) {
            numbers[i] = ((Number) items[i]).intValue();
        }
        return numbers;
    }

    static String text(Map<String, Object> map, String key) {
        Object value = value(map, key);
        return value == null ? "" : value.toString();
    }
}
