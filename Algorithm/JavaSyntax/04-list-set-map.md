# 04. List / Set / Map

모두 `import java.util.*;` 로 해결.

## ArrayList

```java
List<Integer> list = new ArrayList<>();
list.add(10);           // 끝에 추가
list.add(0, 5);         // 0 번에 삽입 [5, 10]
list.get(0);            // 5
list.set(0, 7);         // 교체 [7, 10]
list.size();            // 2
list.contains(10);      // true
list.indexOf(10);       // 1 (없으면 -1)
list.isEmpty();
list.clear();
```

### remove(int) vs remove(Object) 함정

```java
List<Integer> list =
        new ArrayList<>(List.of(10, 20, 30));

list.remove(1);                   // 인덱스! [10, 30]
list.remove(Integer.valueOf(30)); // 값 → [10]
list.remove((Integer) 10);        // 값 → []
```

> `List<Integer>` 에서 `remove(int)` 는 **인덱스**.
> 값 삭제는 반드시 `Integer.valueOf(x)` 로 박싱.

### 2차원 리스트 / 인접 리스트

```java
List<List<Integer>> graph = new ArrayList<>();
for (int i = 0; i <= n; i++) {
    graph.add(new ArrayList<>());
}
graph.get(u).add(v);
graph.get(v).add(u);   // 양방향

for (int next : graph.get(u)) { }

// 가중치 있으면 int[]{to, cost}
List<List<int[]>> wg = new ArrayList<>();
```

배열 버전도 가능 (경고는 무시해도 됨):

```java
List<Integer>[] g = new ArrayList[n + 1];
for (int i = 0; i <= n; i++) g[i] = new ArrayList<>();
```

## Collections 유틸

| 메서드 | 설명 |
|---|---|
| `Collections.sort(list)` | 오름차순 |
| `Collections.sort(list, cmp)` | 비교자 정렬 |
| `list.sort(cmp)` | 위와 같음 |
| `Collections.reverse(list)` | 뒤집기 |
| `Collections.max(list)` | 최대 |
| `Collections.min(list)` | 최소 |
| `Collections.swap(list, i, j)` | 교환 |
| `Collections.frequency(list, x)` | x 개수 |
| `Collections.reverseOrder()` | 내림차순 비교자 |
| `Collections.nCopies(n, x)` | x 를 n 개 (불변) |

```java
Collections.sort(list, Collections.reverseOrder());
list.sort(Comparator.reverseOrder());  // 같은 뜻
list.sort(null);                       // 오름차순

List<Integer> zeros =
        new ArrayList<>(Collections.nCopies(5, 0));
```

## HashSet

```java
Set<Integer> set = new HashSet<>();
set.add(3);          // 추가 성공 시 true
set.add(3);          // 이미 있으면 false
set.contains(3);     // true
set.remove(3);       // 값 삭제
set.size();

for (int x : set) { }   // 순서 보장 X

// 배열 → Set
Set<String> s = new HashSet<>(Arrays.asList(arr));
```

- `add` 반환값으로 중복 체크 가능:
  `if (!set.add(x)) { /* 중복 */ }`
- 좌표 저장: `set.add(x + "," + y)` 또는
  `set.add(x * 10000 + y)`.
- `int[]` 는 Set/Map 키로 쓰면 안 됨 (참조 비교).

### 집합 연산

```java
Set<Integer> a = new HashSet<>(List.of(1, 2, 3));
Set<Integer> b = new HashSet<>(List.of(2, 3, 4));

Set<Integer> inter = new HashSet<>(a);
inter.retainAll(b);   // 교집합 [2, 3]

Set<Integer> union = new HashSet<>(a);
union.addAll(b);      // 합집합 [1, 2, 3, 4]

Set<Integer> diff = new HashSet<>(a);
diff.removeAll(b);    // 차집합 [1]
```

## HashMap

```java
Map<String, Integer> map = new HashMap<>();
map.put("a", 1);
map.get("a");                 // 1
map.get("z");                 // null (NPE 주의)
map.getOrDefault("z", 0);     // 0
map.containsKey("a");         // true
map.containsValue(1);         // true
map.remove("a");
map.size();
```

### 카운팅 (가장 많이 씀)

```java
Map<String, Integer> cnt = new HashMap<>();
for (String w : words) {
    cnt.put(w, cnt.getOrDefault(w, 0) + 1);
}

// merge 버전 (같은 의미)
for (String w : words) {
    cnt.merge(w, 1, Integer::sum);
}
```

### putIfAbsent / computeIfAbsent

```java
map.putIfAbsent("b", 0);  // 없을 때만 넣음

// 인접 리스트 (Map 버전)
Map<String, List<String>> adj = new HashMap<>();
adj.computeIfAbsent(from, k -> new ArrayList<>())
   .add(to);
```

| 메서드 | 키 없을 때 | 키 있을 때 |
|---|---|---|
| `put(k, v)` | 추가 | 덮어씀 |
| `putIfAbsent(k, v)` | 추가 | 그대로 |
| `merge(k, v, f)` | v 넣음 | f(기존, v) |
| `computeIfAbsent(k, f)` | f(k) 넣고 반환 | 기존값 반환 |

### 순회

```java
for (Map.Entry<String, Integer> e : map.entrySet()) {
    String k = e.getKey();
    int v = e.getValue();
}

for (String k : map.keySet()) { }
for (int v : map.values()) { }
```

### 값 기준 정렬

```java
List<Map.Entry<String, Integer>> es =
        new ArrayList<>(map.entrySet());

// 값 내림차순, 같으면 키 오름차순
es.sort((x, y) -> {
    if (!x.getValue().equals(y.getValue()))
        return y.getValue() - x.getValue();
    return x.getKey().compareTo(y.getKey());
});

// 키만 값 기준 정렬
List<String> keys = new ArrayList<>(map.keySet());
keys.sort((x, y) -> map.get(y) - map.get(x));
```

> `x.getValue() != y.getValue()` 는 Integer 참조 비교!
> → `.equals()` 또는 `int` 로 꺼내서 비교.

## LinkedHashMap / LinkedHashSet

넣은 **순서 유지**. 나머지 사용법은 HashMap 과 동일.

```java
Map<String, Integer> m = new LinkedHashMap<>();
Set<Integer> s = new LinkedHashSet<>();
```

## TreeMap (키 정렬)

```java
TreeMap<Integer, String> tm = new TreeMap<>();
tm.put(10, "a"); tm.put(20, "b"); tm.put(30, "c");
```

변수 타입을 `TreeMap` 으로 선언해야 아래 메서드 사용 가능
(`Map` 으로 선언하면 안 보임).

| 메서드 | 의미 | 예 (키 10,20,30) |
|---|---|---|
| `firstKey()` | 최소 키 | 10 |
| `lastKey()` | 최대 키 | 30 |
| `floorKey(k)` | k 이하 최대 | `floorKey(25)` → 20 |
| `ceilingKey(k)` | k 이상 최소 | `ceilingKey(25)` → 30 |
| `lowerKey(k)` | k 미만 최대 | `lowerKey(20)` → 10 |
| `higherKey(k)` | k 초과 최소 | `higherKey(20)` → 30 |
| `firstEntry()` | 최소 Entry | |
| `pollFirstEntry()` | 최소 꺼내고 삭제 | |
| `pollLastEntry()` | 최대 꺼내고 삭제 | |
| `headMap(k)` | k **미만** 부분 | |
| `headMap(k, true)` | k 이하 부분 | |
| `tailMap(k)` | k **이상** 부분 | |
| `descendingMap()` | 역순 뷰 | |

- 없으면 `floorKey` 등은 **null** 반환 → `Integer` 로 받기.
- `firstKey()` 는 비어있으면 예외.

```java
Integer f = tm.floorKey(5);   // null
if (f != null) { }

// 키 내림차순 TreeMap
TreeMap<Integer, Integer> desc =
        new TreeMap<>(Collections.reverseOrder());
```

### 다중집합(multiset) 패턴

```java
TreeMap<Integer, Integer> ms = new TreeMap<>();
// 추가
ms.merge(x, 1, Integer::sum);
// 삭제
if (ms.merge(x, -1, Integer::sum) == 0) ms.remove(x);
// 최대/최소
int max = ms.lastKey();
int min = ms.firstKey();
```

> `merge` 결과가 null 이면 키가 삭제됨. 위 코드는
> 결과 0 일 때 직접 remove.

## TreeSet (정렬된 Set)

```java
TreeSet<Integer> ts = new TreeSet<>(List.of(10, 20, 30));
ts.first();        // 10
ts.last();         // 30
ts.floor(25);      // 20 (이하)
ts.ceiling(25);    // 30 (이상)
ts.lower(20);      // 10 (미만)
ts.higher(20);     // 30 (초과)
ts.pollFirst();    // 10 꺼내고 삭제
ts.pollLast();     // 30 꺼내고 삭제
ts.headSet(20);    // 20 미만
ts.tailSet(20);    // 20 이상
ts.descendingSet();
```

| TreeMap | TreeSet |
|---|---|
| `firstKey` / `lastKey` | `first` / `last` |
| `floorKey` / `ceilingKey` | `floor` / `ceiling` |
| `lowerKey` / `higherKey` | `lower` / `higher` |
| `pollFirstEntry` | `pollFirst` |
