# 03. 배열

## 선언과 초기화

```java
int[] a = new int[5];          // 0 으로 초기화
int[] b = {1, 2, 3};
int[] c = new int[]{1, 2, 3};  // 반환문에서 사용
return new int[]{x, y};

boolean[] v = new boolean[n];  // false
String[] s = new String[n];    // null 주의!
long[] l = new long[n];

a.length       // 배열 길이 (괄호 없음)
```

| 대상 | 길이 |
|---|---|
| 배열 | `arr.length` |
| String | `s.length()` |
| List/Set/Map | `list.size()` |

## 2차원 배열

```java
int[][] g = new int[r][c];
int[][] h = {{1, 2}, {3, 4}};

int rows = g.length;
int cols = g[0].length;

// 행마다 길이 다른 배열
int[][] jag = new int[3][];
jag[0] = new int[5];
```

```java
// 전체 순회
for (int i = 0; i < g.length; i++) {
    for (int j = 0; j < g[i].length; j++) {
        g[i][j] = 0;
    }
}

for (int[] row : g) {
    for (int x : row) { }
}
```

### String[] → char[][] 격자

```java
String[] board = {"#.#", "..."};
char[][] map = new char[board.length][];
for (int i = 0; i < board.length; i++) {
    map[i] = board[i].toCharArray();
}
```

## Arrays.sort

```java
int[] a = {3, 1, 2};
Arrays.sort(a);            // 오름차순 [1, 2, 3]
Arrays.sort(a, 1, 3);      // [1, 3) 구간만 정렬
```

### 내림차순 (int[] 는 Comparator 불가!)

```java
// 1) Integer[] 로
Integer[] b = {3, 1, 2};
Arrays.sort(b, Collections.reverseOrder());
Arrays.sort(b, (x, y) -> y - x); // 범위 작을 때만

// 2) int[] 오름차순 정렬 후 뒤에서부터 읽기
Arrays.sort(a);
for (int i = a.length - 1; i >= 0; i--) { }
```

> `Arrays.sort(int[], Comparator)` 는 **컴파일 에러**.
> Comparator 는 객체 배열(`Integer[]`, `int[][]`,
> `String[]`)에만.

### int[] ↔ Integer[]

```java
Integer[] boxed = Arrays.stream(a)
        .boxed().toArray(Integer[]::new);
int[] back = Arrays.stream(boxed)
        .mapToInt(Integer::intValue).toArray();
```

### 2차원 배열 열 기준 정렬

```java
int[][] p = {{1, 3}, {2, 1}, {1, 2}};

// 0번 열 오름차순
Arrays.sort(p, (x, y) -> x[0] - y[0]);

// 0번 오름차순, 같으면 1번 내림차순
Arrays.sort(p, (x, y) -> {
    if (x[0] != y[0])
        return Integer.compare(x[0], y[0]);
    return Integer.compare(y[1], x[1]);
});

// Comparator 메서드
Arrays.sort(p, Comparator.comparingInt(x -> x[1]));
```

### String[] 정렬

```java
String[] s = {"b", "a", "C"};
Arrays.sort(s);                       // 사전순
Arrays.sort(s, Collections.reverseOrder());
Arrays.sort(s, (x, y) -> x.length() - y.length());
```

## Arrays.fill

```java
int[] d = new int[n];
Arrays.fill(d, Integer.MAX_VALUE);
Arrays.fill(d, 1, 3, -1);    // [1, 3) 구간

// 2차원은 행마다
int[][] dist = new int[r][c];
for (int[] row : dist) Arrays.fill(row, -1);
```

> `Arrays.fill(dist, -1)` (2차원 그대로) 는
> **런타임 에러** (ArrayStoreException).

## 복사

```java
int[] a = {1, 2, 3, 4};
int[] b = a.clone();                 // 전체 복사
int[] c = Arrays.copyOf(a, 2);       // [1, 2]
int[] d = Arrays.copyOf(a, 6);       // [1,2,3,4,0,0]
int[] e = Arrays.copyOfRange(a, 1, 3); // [2, 3]
```

- `copyOfRange(a, from, to)` : from 포함, to 미포함.
- `int[] b = a;` 는 복사 아님 (같은 배열 참조).

### 2차원 깊은 복사 (함정!)

```java
int[][] g = {{1, 2}, {3, 4}};

int[][] bad = g.clone();   // 얕은 복사!
bad[0][0] = 9;             // g[0][0] 도 9 가 됨

int[][] good = new int[g.length][];
for (int i = 0; i < g.length; i++) {
    good[i] = g[i].clone();
}
```

## 출력 (디버깅)

```java
int[] a = {1, 2};
int[][] g = {{1, 2}, {3, 4}};

System.out.println(a);  // [I@1b6d.. (주소)
System.out.println(Arrays.toString(a));   // [1, 2]
System.out.println(Arrays.deepToString(g));
// [[1, 2], [3, 4]]
```

## 비교 / 검색

```java
Arrays.equals(a, b);       // 1차원 내용 비교
Arrays.deepEquals(g, h);   // 2차원 내용 비교
// a.equals(b) 는 참조 비교라서 X

Arrays.sort(a);                      // 정렬 필수
int idx = Arrays.binarySearch(a, 5);
// 있으면 인덱스 (중복이면 아무거나)
// 없으면 -(삽입위치) - 1  → 음수
```

> 정확한 lower/upper bound 가 필요하면 직접 구현:

```java
// key 이상이 처음 나오는 위치
int lowerBound(int[] a, int key) {
    int lo = 0, hi = a.length;
    while (lo < hi) {
        int mid = (lo + hi) >>> 1;
        if (a[mid] < key) lo = mid + 1;
        else hi = mid;
    }
    return lo;
}
// upperBound: a[mid] <= key 로 바꾸면 됨
```

## Arrays.asList 함정

```java
String[] arr = {"a", "b"};
List<String> fixed = Arrays.asList(arr);
fixed.set(0, "z");   // OK (원본 arr 도 바뀜)
fixed.add("c");      // UnsupportedOperationException

// 수정 가능한 리스트로
List<String> ok = new ArrayList<>(Arrays.asList(arr));

int[] nums = {1, 2};
Arrays.asList(nums);  // List<int[]> (원소 1개!) 함정
```

- `List.of(...)` 도 **불변** (set/add 모두 불가).

## 격자 방향 배열 dx/dy

```java
// 상 하 좌 우
int[] dx = {-1, 1, 0, 0};
int[] dy = {0, 0, -1, 1};

for (int d = 0; d < 4; d++) {
    int nx = x + dx[d];
    int ny = y + dy[d];
    if (nx < 0 || ny < 0 || nx >= n || ny >= m)
        continue;
    // ...
}
```

```java
// 8방향
int[] dx8 = {-1, -1, -1, 0, 0, 1, 1, 1};
int[] dy8 = {-1, 0, 1, -1, 1, -1, 0, 1};
```

```java
// 시계방향 회전용 (상 우 하 좌)
int[] dx = {-1, 0, 1, 0};
int[] dy = {0, 1, 0, -1};
int right = (dir + 1) % 4;  // 오른쪽으로 90도
int left  = (dir + 3) % 4;  // 왼쪽으로 90도
```

### 2차원 배열 90도 회전 (시계)

```java
int[][] rotate(int[][] a) {
    int n = a.length, m = a[0].length;
    int[][] r = new int[m][n];
    for (int i = 0; i < n; i++)
        for (int j = 0; j < m; j++)
            r[j][n - 1 - i] = a[i][j];
    return r;
}
```
