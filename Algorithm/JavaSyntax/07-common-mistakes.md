# 07. 자주 하는 실수 체크리스트

제출 전에 위에서부터 훑어보기.

## 1. Integer 를 == 로 비교

```java
Integer a = 127, b = 127;
a == b         // true  (-128~127 캐시)
Integer c = 128, d = 128;
c == d         // false! (다른 객체)
c.equals(d)    // true
```

- `map.get(x) == map.get(y)` → 작은 값에서만 맞아서 더 위험.
- **수정**: `.equals()` 또는 `int` 변수로 꺼내서 비교.

```java
int x = map.get(k1), y = map.get(k2);
if (x == y) { }
```

## 2. int 오버플로

```java
int a = 50_000;
long r1 = a * a;          // X 오버플로 후 대입
long r2 = (long) a * a;   // O
```

- 누적합, 곱, 거리 합 → **long**.
- `Integer.MAX_VALUE + 1` → 음수. INF 에 더하지 말 것.
- 비교자 `a - b` → `Integer.compare(a, b)`.

## 3. 순회 중 컬렉션 수정

```java
// X: ConcurrentModificationException
for (int x : list) {
    if (x % 2 == 0) list.remove(Integer.valueOf(x));
}

// O: removeIf
list.removeIf(x -> x % 2 == 0);

// O: Iterator
Iterator<Integer> it = list.iterator();
while (it.hasNext()) {
    if (it.next() % 2 == 0) it.remove();
}

// O: 인덱스 역순
for (int i = list.size() - 1; i >= 0; i--) {
    if (list.get(i) % 2 == 0) list.remove(i);
}
```

- Map 도 같음: `map.entrySet().removeIf(e -> ...)`.
- 키 목록 복사 후 순회:
  `for (String k : new ArrayList<>(map.keySet()))`.

## 4. remove(int) vs remove(Object)

```java
List<Integer> list = new ArrayList<>(List.of(5, 6, 7));
list.remove(1);                   // 인덱스 1 → [5, 7]
list.remove(Integer.valueOf(7));  // 값 7 → [5]
```

## 5. 얕은 복사

```java
int[][] copy = grid.clone();  // X 행은 공유
int[][] deep = new int[grid.length][];
for (int i = 0; i < grid.length; i++)
    deep[i] = grid[i].clone();    // O

List<Integer> ref = list;                  // X
List<Integer> cp = new ArrayList<>(list);  // O
```

- 백트래킹에서 결과 저장 시 **반드시 복사본**:
  `result.add(new ArrayList<>(path));`

## 6. char + int 타입

```java
char c = 'a';
c + 1                  // int 98
(char) (c + 1)         // 'b'
c += 1;                // 'b' (자동 캐스팅)
"" + c + 1             // "a1"
c + 1 + ""             // "98"
sb.append(c + 1);      // "98" 들어감!
sb.append((char) (c + 1)); // "b"
```

- `'7' - '0'` → 7, 그냥 `'7'` 은 55.

## 7. 루프 안 String 이어붙이기

```java
String s = "";
for (int i = 0; i < n; i++) s += i;  // X O(n^2)

StringBuilder sb = new StringBuilder();
for (int i = 0; i < n; i++) sb.append(i);  // O
String r = sb.toString();
```

## 8. 재귀 깊이 (StackOverflowError)

- 기본 스택으로 깊이 약 **1만 ~ 수만** 정도가 한계.
- 노드 10만 개 일자 그래프 DFS → 터질 수 있음.
- **수정**: 반복문 + `ArrayDeque` 스택으로 DFS,
  또는 BFS 로 대체.

```java
// 반복 DFS
Deque<Integer> st = new ArrayDeque<>();
st.push(start);
visited[start] = true;
while (!st.isEmpty()) {
    int u = st.pop();
    for (int v : graph.get(u)) {
        if (!visited[v]) {
            visited[v] = true;
            st.push(v);
        }
    }
}
```

## 9. BFS 방문 처리 시점

```java
// X: 꺼낼 때 방문 처리 → 중복 삽입
// O: 넣을 때 방문 처리
visited[sx][sy] = true;
q.offer(new int[]{sx, sy});
while (!q.isEmpty()) {
    int[] cur = q.poll();
    // ... nx, ny 계산
    if (!visited[nx][ny]) {
        visited[nx][ny] = true;   // 여기서!
        q.offer(new int[]{nx, ny});
    }
}
```

- 시작점도 넣을 때 방문 처리 잊지 말기.
- 다익스트라는 반대: 꺼낼 때 확정 (`d > dist[u]` 스킵).

## 10. 격자 범위 체크 순서

```java
// X: 범위 밖 접근 먼저 → ArrayIndexOutOfBounds
if (map[nx][ny] == 1 && nx >= 0 ...)

// O: 범위 먼저 (단락 평가)
if (nx >= 0 && ny >= 0 && nx < n && ny < m
        && map[nx][ny] == 1)
```

- 행/열 헷갈림: `n = map.length` (행),
  `m = map[0].length` (열).

## 11. map.get() 이 null

```java
Map<String, Integer> m = new HashMap<>();
int v = m.get("x");              // X NPE (언박싱)
int w = m.getOrDefault("x", 0);  // O
```

## 12. 정수 나눗셈 / 실수

```java
int a = 5, b = 2;
double r1 = a / b;            // 2.0
double r2 = (double) a / b;   // 2.5
```

- 음수 나머지: `-7 % 3 == -1` → `Math.floorMod(-7, 3)` = 2.

### 올림: `Math.ceil(int / int)` 은 올림이 안 된다

```java
Math.ceil(7 / 3)            // X  7/3 이 이미 2 → 2.0
Math.ceil((double) 7 / 3)   // O  3.0
(7 + 3 - 1) / 3             // O  3  ← 정수 올림 공식 (추천)
```

- 출처: 주차 요금 계산 (92341) 오답노트.

## 13. String 비교 / 수정

- `s1 == s2` X → `s1.equals(s2)`.
- `s.replace(...)`, `s.toUpperCase()` 결과는 **재대입**.
- `split(".")` X → `split("\\.")`.

## 14. Arrays / List 함정

- `Arrays.asList(arr).add(x)` → 예외 (고정 크기).
- `List.of(...)` 는 불변.
- `Arrays.sort(int[], cmp)` 불가 → `Integer[]` 로.
- `Arrays.fill(int[][], v)` 불가 → 행마다 fill.
- `System.out.println(arr)` → 주소 출력.
  `Arrays.toString(arr)` 사용.

## 15. static 필드 초기화

- 여러 테스트 케이스가 같은 JVM 에서 돌면
  **static 필드 값이 이전 케이스에서 남을 수 있음**.
- 인스턴스 필드를 쓰거나, solution() 첫 줄에서 초기화.

## 15-1. Java 버전 함정 (inner class enum, toList)

```java
class Solution {
    class Item {                       // static 아닌 inner class
        enum Type {A, B}               // X Java 15 이하 컴파일 에러
    }
    static class Item2 {               // O static nested class
        enum Type {A, B}
    }
}
```

- 헬퍼 클래스는 **`static class`** 로.
- `stream().toList()` 는 Java 16+ → 버전 모르면 `.collect(Collectors.toList())`.
- 정렬된 키가 필요하면 stream 정렬 대신 `TreeMap`.
- 출처: 주차 요금 계산 (92341) 오답노트.

## 16. 빈 컬렉션 접근

| 호출 | 비었을 때 |
|---|---|
| `deque.pop()` | 예외 |
| `deque.peek()` / `poll()` | null |
| `pq.poll()` / `pq.peek()` | null |
| `list.get(0)` | 예외 |
| `Collections.max(empty)` | 예외 |
| `treeMap.firstKey()` | 예외 |
| `treeMap.floorKey(k)` | null (없으면) |

- null 을 `int` 로 받으면 NPE → `Integer` 로 받거나
  `isEmpty()` 먼저.

## 17. 기타

- 반복문 변수 범위: `<=` vs `<` (off-by-one).
- 1-indexed 노드면 배열 크기 `n + 1`.
- 2차원 `new int[n][m]` 순서 = [행][열].
- 정답 배열 순서 요구 조건 (오름차순 등) 확인.
- 결과가 "없음"일 때 반환값 (-1, 빈 배열 `new int[0]`,
  `{-1}`) 문제에서 확인.
