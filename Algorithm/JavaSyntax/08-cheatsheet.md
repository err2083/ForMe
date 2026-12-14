# 08. 시험 직전 치트시트

```java
import java.util.*;
```

## 변환

```java
list.stream().mapToInt(i -> i).toArray(); // List→int[]
list.toArray(new String[0]);              // List→String[]
list.toArray(new int[0][]);               // →int[][]
Arrays.stream(a).boxed().toArray(Integer[]::new);
new ArrayList<>(Arrays.asList(strArr));
Integer.parseInt(s); String.valueOf(n);
c - '0';  c - 'a';  (char) ('a' + i);
Integer.toString(n, 2); Integer.parseInt(s, 2);
Integer.toBinaryString(n); Integer.bitCount(n);
```

## 숫자

```java
Integer.MAX_VALUE; Long.MAX_VALUE;
(long) a * b;
Math.max / min / abs; (long) Math.pow(a, b);
(a + b - 1) / b;           // 올림 나눗셈
Math.floorMod(x, m);       // 음수 안전 나머지
```

## String / StringBuilder

```java
s.length(); s.charAt(i); s.substring(a, b);
s.indexOf(t); s.contains(t); s.split("\\s+");
s.toCharArray(); s.equals(t); s.compareTo(t);
String.join(",", arr); "ab".repeat(3);
Character.isDigit(c); Character.isLetter(c);
Character.toUpperCase(c);

sb.append(x); sb.insert(i, x); sb.reverse();
sb.deleteCharAt(i); sb.setCharAt(i, c);
sb.setLength(sb.length() - 1); sb.toString();
```

## 배열

```java
Arrays.sort(a); Arrays.sort(a, from, to);
Arrays.sort(boxed, Collections.reverseOrder());
Arrays.sort(g, (x, y) -> x[0] - y[0]);
Arrays.fill(a, -1);  // 2차원은 행마다
a.clone(); Arrays.copyOfRange(a, from, to);
Arrays.toString(a); Arrays.deepToString(g);
Arrays.binarySearch(a, key);  // 정렬 후
```

## List / Set / Map

```java
list.add(x); list.get(i); list.set(i, x);
list.remove(i);  list.remove(Integer.valueOf(x));
Collections.sort / reverse / max / min / swap;
Collections.frequency(list, x);

set.add(x)  // 중복이면 false
set.contains(x); set.remove(x);

map.getOrDefault(k, 0);
map.merge(k, 1, Integer::sum);
map.putIfAbsent(k, v);
map.computeIfAbsent(k, z -> new ArrayList<>())
   .add(v);
for (Map.Entry<K, V> e : map.entrySet())
    e.getKey(); e.getValue();
```

## TreeMap / TreeSet

```java
tm.firstKey(); tm.lastKey();
tm.floorKey(k);    // <= k
tm.ceilingKey(k);  // >= k
tm.lowerKey(k);    // <  k
tm.higherKey(k);   // >  k
tm.pollFirstEntry(); tm.headMap(k); tm.tailMap(k);

ts.first(); ts.last(); ts.floor(k); ts.ceiling(k);
ts.lower(k); ts.higher(k); ts.pollFirst();
```

## Stack / Queue / Deque / PQ

```java
Deque<Integer> st = new ArrayDeque<>();
st.push(x); st.pop(); st.peek();

Queue<Integer> q = new ArrayDeque<>();
q.offer(x); q.poll(); q.peek();

dq.offerFirst / offerLast / pollFirst / pollLast;
dq.peekFirst / peekLast;

new PriorityQueue<>();                       // 최소
new PriorityQueue<>(Collections.reverseOrder()); // 최대
new PriorityQueue<int[]>(
    (a, b) -> Integer.compare(a[1], b[1]));
```

## 정렬

```java
(a, b) -> Integer.compare(a, b)   // 오름
(a, b) -> Integer.compare(b, a)   // 내림
Comparator.comparingInt(String::length)
    .thenComparing(Comparator.naturalOrder())
    .reversed();
// compareTo(o): Integer.compare(this.x, o.x)
```

## 템플릿

```java
int[] dx = {-1, 1, 0, 0}, dy = {0, 0, -1, 1};
if (nx < 0 || ny < 0 || nx >= n || ny >= m) continue;

List<List<Integer>> g = new ArrayList<>();
for (int i = 0; i <= n; i++) g.add(new ArrayList<>());

for (int[] row : dist) Arrays.fill(row, -1);
```

## 마지막 확인 5가지

1. Integer 비교 → `equals` / int 로 꺼내기
2. 곱셈·합 → long
3. BFS → 넣을 때 visited
4. 2차원 복사 → 행마다 clone
5. `remove(int)` 는 인덱스
