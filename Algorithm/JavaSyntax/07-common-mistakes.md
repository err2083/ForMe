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

### 9-1. BFS 는 첫 방문 = 최단 거리 ("더 작으면 갱신" 은 필요 없음)

```java
// X: 다익스트라처럼 최솟값 갱신 → BFS 에선 의미 없는 코드
if (dist[nx][ny] == -1 || dist[nx][ny] > dist[x][y] + 1) ...

// O: 첫 방문만 기록
if (dist[nx][ny] == -1) {
    dist[nx][ny] = dist[x][y] + 1;
    q.add(new int[]{nx, ny});
}
```

- 가중치가 모두 1 이면 먼저 도달한 쪽이 항상 최단.
- `dist` 를 `-1` 로 채우면 **방문 배열 + 도달 불가 답(-1)** 을 겸한다.
- 목표 칸을 꺼낸 순간 `return dist[x][y]` 해도 된다.
- 출처: 리코쳇 로봇 (169199) 오답노트.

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

### 10-1. 방향 배열 — x 가 행이면 (1, 0) 은 ↓ 이다

```java
// X: 수학 좌표계로 생각 → (1, 0) 을 → 로 착각
// O: x = 행(위아래), y = 열(좌우). 위로 가면 x - 1
int[] dx = {-1, 1, 0, 0};   // 상 하
int[] dy = {0, 0, -1, 1};   // 좌 우

// 회전이 필요한 문제: 시계 방향 순서로 고정
int[] dx = {-1, 0, 1, 0};   // 상 우 하 좌
int[] dy = {0, 1, 0, -1};
d = (d + 1) % 4;            // 오른쪽 회전
d = (d + 3) % 4;            // 왼쪽 회전
```

- 4방향을 다 쓰는 문제에선 주석이 틀려도 정답 → **방향 순서가 중요한 문제에서 터진다**.
- 템플릿을 외워서 매번 같은 순서로 쓴다.

### 10-2. 벽까지 미끄러지기 (빙판, 리코쳇)

```java
// 다음 칸을 보고, 막혔으면 멈춘다
int nx = x, ny = y;
while (true) {
    int tx = nx + dx[d], ty = ny + dy[d];
    if (tx < 0 || ty < 0 || tx >= n || ty >= m || map[tx][ty] == 'D') break;
    nx = tx; ny = ty;
}
// (nx, ny) 가 멈춘 칸. 못 움직였으면 (x, y) 그대로.
```

- X: `for (i < 101)` 처럼 보드 크기에 기댄 매직 넘버, 방향별로 코드 복붙.
- 노드 = **멈춘 칸** 만. 지나가는 칸은 방문 처리하지 않는다.
- 출처: 리코쳇 로봇 (169199) 오답노트.

### 10-3. 정해진 칸은 방향 배열 말고 직접 쓴다 (방향 배열 실수 2회째)

```java
// X: 번역이 필요한 코드 → 틀려도 안 보인다
check(x + dx[1], y + dy[1]);          // 실제로는 (x, y) 를 봐야 했음
check(x + dx[1] + dx[2], y + dy[1] + dy[2]);

// O: 무슨 칸인지 바로 보인다
isPillar(x, y);        // 이 칸 기둥
isPillar(x + 1, y - 1); // 오른쪽 아래 기둥
```

- 방향 배열은 **4방향을 for문으로 돌 때만** (BFS, 이동 시뮬레이션).
- "왼쪽 보", "아래 기둥"처럼 **정해진 몇 칸**은 `x - 1`, `y + 1` 로 직접.
- 출처: 기둥과 보 설치 (60061) 오답노트. 이 오프셋 하나로 약 9시간을 썼다.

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

### 12-1. 비율 계산은 곱하기 먼저, 나누기 나중

```java
int price = 1250, d = 40;              // 40% 할인
(price / 100) * (100 - d)    // X  12 * 60 = 720 (소수점 잘림)
price * (100 - d) / 100      // O  75000 / 100 = 750
```

- 먼저 나누면 소수점이 잘린 채로 곱해져서 오차가 커진다.
- "가격은 100의 배수" 같은 조건 덕분에 맞는 코드는 습관이 되면 위험하다.
- 곱한 값이 커질 수 있으면 int 오버플로(2번)도 확인 → `long`.
- 출처: 이모티콘 할인행사 (150368) 오답노트.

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

## 18. 삭제·변경 검사 = 바꿔 보고, 전체 재검사, 안 되면 되돌리기

```java
// X: 영향받는 이웃을 경우마다 나열 → 나열한 칸 수만큼 실수할 곳
// O: 판정 함수 하나 + 전체 재검사
target[x][y] = false;              // 일단 지운다
if (!allStand()) target[x][y] = true;  // 남은 것 중 하나라도 못 버티면 되돌린다
```

- 설치용·삭제용 판정을 두 벌 만들지 않는다. **`canStand` 하나**.
- 먼저 제약으로 계산: 명령 수 × 전체 칸 수가 수천만 이하면 전체 재검사로 충분.
- 오답이면 작은 예시를 케이스마다 손으로 따라간다 (10분). 문제당 상한 90분.
- 출처: 기둥과 보 설치 (60061) 오답노트.

## 19. 경우의 수를 표로 나열하기 전에 공통 조건을 찾는다

```java
// △: 회전 8가지 × 오프셋 4개 = 손으로 맞출 숫자 32개
int[] dr = {..12개..}, dc = {..}, ifdr = {..}, ifdc = {..};

// O: 옆 두 칸이 비었으면 그쪽으로 축 2개 모두 회전 가능
if (ok(r + s, c) && ok(r + s, c + 1)) { /* 회전 2개 push */ }
```

- 경우가 8개쯤으로 늘어나면 멈추고, 두 경우만 **그림으로** 그려 조건이 같은지 본다.
- 이동과 회전은 for문을 나눈다. `if (i > 3 && i < 8)`처럼 번호에 뜻을 숨기지 않는다.
- 출처: 블록 이동하기 (60063) 오답노트. 18번(이웃 나열 대신 전체 재검사)과 같은 종류.

## 20. 대표 셀을 쓰면 읽을 때도 대표를 거친다

```java
// X: 쓰기만 대표를 거치고, 출력은 직접 읽음 → 병합된 셀이 EMPTY로 나온다
answer.add(map[r][c][0] == null ? "EMPTY" : map[r][c][0]);

// O: 읽기도 쓰기도 같은 메서드를 거친다
String v = getMergeValue(r, c);
answer.add(v == null ? "EMPTY" : v);
```

- 내부 상태를 찍어 봐서 맞는데 답이 틀리면 **출력하는 코드**를 의심한다.
- `if (x == null) ... else if (x != null) ... else if (...)`의 세 번째는 죽은 코드다.
- 명령이 여러 개인 문제는 명령마다 3줄짜리 예시로 확인한다.
- 출처: 표 병합 (150366) 오답노트. `print` 하나 때문에 2시간 30분을 썼다.

## 21. "고른다 / 안 고른다" 재귀에는 for문이 없다

```java
// X: for문과 "안 고름" 호출을 섞음 → 같은 경우를 여러 번 만든다
for (int i = start; i < N; i++) { dfs(i + 1); 고름; dfs(i + 1); 되돌림; }

// O: i번째를 정하고 다음으로
if (i == N) { 결과 비교; return; }
고름; dfs(i + 1); 되돌림;
dfs(i + 1);              // 안 고름
```

- dfs 전에 **단계 / 선택지 / 끝나는 조건**을 한 줄씩 적는다. 단계가 과녁이면 끝도 과녁 기준이다.
- 답 배열은 `best = map.clone()`으로 복사해서 저장한다.
- 출처: 양궁대회 (92342) 오답노트.
