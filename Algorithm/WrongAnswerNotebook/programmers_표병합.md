# 표 병합 (Lv3, 2023 카카오 공채)

## 문제

<https://school.programmers.co.kr/learn/courses/30/lessons/150366>

- 50 × 50 표에 명령을 차례로 실행하고, `PRINT` 결과를 모아 반환한다. 명령은 최대 1,000개.
- `UPDATE r c value`: 그 셀의 값을 바꾼다. / `UPDATE value1 value2`: value1인 셀을 모두 value2로 바꾼다.
- `MERGE r1 c1 r2 c2`: 두 셀을 병합한다. 둘 다 값이 있으면 **첫 번째 셀의 값**이 남는다.
- `UNMERGE r c`: 병합을 모두 푼다. 값은 **(r, c)만** 가져가고 나머지는 빈다.
- `PRINT r c`: 값을 출력하고, 비었으면 `EMPTY`.

## 내 풀이 (2026-12-25, 힌트 보고 정답)

- 모의고사에서 **2시간**을 쓰고 22점. 그 뒤 **30분** 더 봤지만 못 찾았다.
- 힌트를 받고 **`print` 메서드 하나만** 고쳐서 정답. `merge`, `unmerge`, `update`는 처음부터 맞았다.

### 틀린 곳

```java
// X 처음 코드
private void print(int r, int c) {
    if (map[r][c][0] == null) {                 // ← 병합된 셀(대표 아님)도 여기로 들어간다
        answer.add("EMPTY");
    } else if (map[r][c][0] != null) {
        answer.add(map[r][c][0]);
    } else if (map[r][c][1] != null) {          // ← 절대 실행되지 않는다
        int[] point = getNPoint(r, c);
        answer.add(map[point[0]][point[1]][0]);
    }
}

// O 고친 코드
private void print(int r, int c) {
    String value = getMergeValue(r, c);         // 대표 셀의 값을 읽는다
    if (value == null) {
        answer.add("EMPTY");
    } else {
        answer.add(value);
    }
}
```

### 전체 코드 (정답)

```java
import java.util.*;

class Solution {

    String[][][] map;                            // [0] = 값, [1] = 대표 셀 "r,c"
    List<String> answer;

    public String[] solution(String[] commands) {
        answer = new ArrayList<String>();
        map = new String[51][51][2];

        for (int i = 0; i < commands.length; i++) {
            run(commands[i]);
        }

        String[] convertArr = new String[answer.size()];
        for (int i = 0; i < answer.size(); i++) {
            convertArr[i] = answer.get(i);
        }

        return convertArr;
    }

    private void merge(int r1, int c1, int r2, int c2) {
        // r이 작고 같으면 c가 작은거로 통일하자
        String str1 = getMergeValue(r1, c1);
        String str2 = getMergeValue(r2, c2);
        String point = mergePoint(r1, c1, r2, c2);

        int[] n1 = getNPoint(r1, c1);
        int[] n2 = getNPoint(r2, c2);

        String point2 = map[n1[0]][n1[1]][1];
        String point3 = map[n2[0]][n2[1]][1];

        map[r1][c1][1] = point;
        map[r2][c2][1] = point;

        for (int i = 0; i < map.length; i++) {
            for (int j = 0; j < map[0].length; j++) {
                if (map[i][j][1] != null
                    && (map[i][j][1].equals(point2)
                        || map[i][j][1].equals(point3)
                        || map[i][j][1].equals(point))) {
                    map[i][j][0] = null;
                    map[i][j][1] = point;        // ← 두 그룹 전체의 대표를 바꾼다. 정확하다
                }
            }
        }

        String[] split = point.split(",");
        if (str1 != null) {
            map[Integer.valueOf(split[0])][Integer.valueOf(split[1])][0] = str1;
        } else if (str1 == null && str2 != null) {
            map[Integer.valueOf(split[0])][Integer.valueOf(split[1])][0] = str2;
        }
        map[Integer.valueOf(split[0])][Integer.valueOf(split[1])][1] = point;
    }

    private String mergePoint(int r1, int c1, int r2, int c2) {
        int[] n1 = getNPoint(r1, c1);
        int[] n2 = getNPoint(r2, c2);

        int nr1 = n1[0];
        int nc1 = n1[1];

        int nr2 = n2[0];
        int nc2 = n2[1];

        if (nr1 < nr2) {
            return nr1 + "," + nc1;
        } else if (nr1 == nr2) {
            if (nc1 <= nc2) {
                return nr1 + "," + nc1;
            } else if (nc1 > nc2) {
                return nr2 + "," + nc2;
            }
        }

        return nr2 + "," + nc2;
    }

    private void update1(int r, int c, String value) {
        int[] np = getNPoint(r, c);
        int nr = np[0];
        int nc = np[1];

        map[nr][nc][0] = value;
    }

    private void update2(String value1, String value2) {
        for (int i = 0; i < map.length; i++) {
            for (int j = 0; j < map[0].length; j++) {
                if (map[i][j][0] != null && map[i][j][0].equals(value1)) {
                    map[i][j][0] = value2;
                }
            }
        }
    }

    private void unmerge(int r, int c) {
        int[] np = getNPoint(r, c);
        int nr = np[0];
        int nc = np[1];

        String str = map[nr][nc][0];             // ← 지우기 전에 값을 챙겨 둔다. 정확하다
        String sb = nr + "," + nc;

        for (int i = 0; i < map.length; i++) {
            for (int j = 0; j < map[0].length; j++) {
                if (map[i][j][1] != null && map[i][j][1].equals(sb)) {
                    map[i][j][1] = null;
                    map[i][j][0] = null;
                }
            }
        }
        map[r][c][0] = str;
    }

    private String getMergeValue(int r, int c) {
        int[] np = getNPoint(r, c);
        return map[np[0]][np[1]][0];
    }

    private void print(int r, int c) {
        String value = getMergeValue(r, c);
        if (value == null) {
            answer.add("EMPTY");
        } else {
            answer.add(value);
        }
    }

    private int[] getNPoint(int r, int c) {
        int nr = r;
        int nc = c;
        if (map[r][c][0] == null && map[r][c][1] != null) {
            String[] split = map[r][c][1].split(",");
            nr = Integer.valueOf(split[0]);
            nc = Integer.valueOf(split[1]);
        }

        return new int[] {nr, nc};
    }

    private void run(String command) {
        String[] value = command.split(" ");
        if (command.contains("UPDATE") && value.length == 4) {
            update1(Integer.valueOf(value[1]), Integer.valueOf(value[2]), value[3]);
        } else if (command.contains("UPDATE") && value.length == 3) {
            update2(value[1], value[2]);
        } else if (command.contains("MERGE") && !command.contains("UNMERGE")) {
            merge(Integer.valueOf(value[1]), Integer.valueOf(value[2]), Integer.valueOf(value[3]), Integer.valueOf(value[4]));
        } else if (command.contains("UNMERGE")) {
            unmerge(Integer.valueOf(value[1]), Integer.valueOf(value[2]));
        } else if (command.contains("PRINT")) {
            print(Integer.valueOf(value[1]), Integer.valueOf(value[2]));
        }
    }
}
```

## 해답 (모범 답안): 셀 번호 + 그룹 번호 배열

핵심: **셀마다 대표 번호 `group[id]`를 두고, 값은 항상 대표의 `val`에서만 읽고 쓴다.**

- 셀 (r, c)를 번호 하나 `id = r * 51 + c`로 바꾼다. `"r,c"` 문자열을 만들고 자를 필요가 없다.
- 내 풀이와 같은 생각이다. 대표를 문자열 대신 `int`로 저장한 것만 다르다.
- 시간: 명령 1,000 × 셀 2,601 ≈ 260만. 매번 전체를 훑어도 충분해서 **유니온 파인드가 필요 없다.**

```java
import java.util.*;

class Solution {
    static final int W = 51, SIZE = W * W;
    int[] group = new int[SIZE];          // 대표 셀 번호. 처음엔 자기 자신
    String[] val = new String[SIZE];      // 대표 셀에만 값이 있다. null = 빈 셀

    public String[] solution(String[] commands) {
        for (int i = 0; i < SIZE; i++) group[i] = i;
        List<String> answer = new ArrayList<>();

        for (String command : commands) {
            String[] t = command.split(" ");
            switch (t[0]) {
                case "UPDATE":
                    if (t.length == 4) val[find(t[1], t[2])] = t[3];
                    else replace(t[1], t[2]);
                    break;
                case "MERGE":
                    merge(find(t[1], t[2]), find(t[3], t[4]));
                    break;
                case "UNMERGE":
                    unmerge(id(t[1], t[2]));
                    break;
                case "PRINT":
                    String v = val[find(t[1], t[2])];
                    answer.add(v == null ? "EMPTY" : v);
                    break;
            }
        }
        return answer.toArray(new String[0]);
    }

    int id(String r, String c) {
        return Integer.parseInt(r) * W + Integer.parseInt(c);
    }

    int find(String r, String c) {        // 읽기도 쓰기도 전부 여기를 거친다
        return group[id(r, c)];
    }

    void replace(String from, String to) {
        for (int i = 0; i < SIZE; i++) if (from.equals(val[i])) val[i] = to;
    }

    void merge(int a, int b) {            // a, b는 대표 번호
        if (a == b) return;               // 이미 같은 그룹
        if (val[a] == null) val[a] = val[b];
        val[b] = null;
        for (int i = 0; i < SIZE; i++) if (group[i] == b) group[i] = a;
    }

    void unmerge(int cell) {
        int g = group[cell];
        String v = val[g];
        val[g] = null;
        for (int i = 0; i < SIZE; i++) if (group[i] == g) group[i] = i;
        val[cell] = v;                    // 값은 (r, c)만 가져간다
    }
}
```

- 랜덤 명령 묶음 5,000개(묶음당 200개)에서 고친 내 풀이와 결과가 전부 같았다.

## note (오답노트)

### 잘한 점

- **대표 셀 하나에만 값을 두는** 설계가 맞았다. 이 문제의 핵심이다.
- 병합할 때 두 셀만이 아니라 **두 그룹 전체**의 대표를 바꿨다. 자주 틀리는 함정이다.
- `UNMERGE`에서 지우기 전에 값을 먼저 챙겼다. 이것도 자주 틀리는 함정이다.
- 제약이 작아서 전체를 훑는 단순한 방법을 골랐다.

### 1. 대표로 가는 규칙은 읽을 때도 지킨다 (틀린 원인)

- `update1`, `merge`, `unmerge`는 모두 `getNPoint`를 거쳤는데 **`print`만 `map[r][c][0]`을 직접** 읽었다.
- 대표가 아닌 셀은 `[0]`이 항상 `null`이라, 병합된 셀을 출력하면 `EMPTY`가 나왔다.
- 확인 방법: 다 짠 뒤 `map[r][c]`를 검색해서 **대표를 안 거치고 직접 쓰는 곳**을 하나씩 본다.

### 2. `== null` 다음에 `!= null`이 오면 세 번째 분기는 죽은 코드다

```java
if (x == null) ...
else if (x != null) ...
else if (y != null) ...   // 절대 안 온다
```

- 병합된 셀을 처리하려고 세 번째 분기를 **써 두기는 했다.** 순서 때문에 실행되지 않았을 뿐이다.
- 앞의 두 조건이 모든 경우를 덮으면 그 뒤는 버그 신호다.

### 3. 못 찾을 때는 명령마다 3줄 예시로 확인한다

```
UPDATE 1 1 a
MERGE 1 1 1 2
PRINT 1 2        → a가 나와야 하는데 EMPTY
```

- 디버그 출력은 표의 **내부 상태**만 찍었다. 상태는 맞으니 봐도 이상한 곳이 없다.
- 내부 상태가 맞는데 답이 틀리면 **출력하는 코드**를 의심한다.
- 가장 쉬워 보이는 메서드도 검토 대상에서 빼지 않는다.
- 명령이 여러 개인 문제는 명령마다 "병합된 셀 중 **대표가 아닌 셀**"에 한 번씩 실행해 본다.

### 4. 작은 것들

- 대표를 `"r,c"` 문자열로 두면 `split`과 `Integer.valueOf`가 계속 나온다. `r * 51 + c` 번호 하나가 짧다.
- `command.contains("MERGE") && !command.contains("UNMERGE")` → `value[0].equals("MERGE")`.
- 리스트를 배열로: `answer.toArray(new String[0])`.
- 제출 전에 디버그 `println`을 지운다. (경주로 건설에 이어 2회째)

### 오늘 외울 것

1. 병합 문제는 **대표에만 값을 두고, 읽기와 쓰기 모두 대표를 거친다.**
2. 내부 상태가 맞는데 답이 틀리면 **출력 코드**를 본다.
3. 막히면 전체 코드를 다시 읽지 말고 **명령마다 3줄 예시**를 돌린다.
4. `== null` / `!= null` 뒤의 `else if`는 죽은 코드다.
