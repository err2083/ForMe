# 베스트앨범 (Lv3)

## 문제

<https://school.programmers.co.kr/learn/courses/30/lessons/42579>

- 노래 i의 장르 `genres[i]`, 재생 횟수 `plays[i]`. 장르별로 노래를 최대 2개씩 골라 고유 번호를 순서대로 반환한다.
- 정렬 기준
  1. 총 재생 횟수가 많은 **장르** 먼저
  2. 장르 안에서는 재생 횟수가 많은 **노래** 먼저
  3. 재생 횟수가 같으면 **고유 번호가 낮은** 노래 먼저
- 노래가 하나뿐인 장르는 하나만 고른다.
- 노래 ≤ 10,000, 장르 < 100. **장르별 총 재생 횟수는 모두 다르다.**

## 내 풀이 (2027-01-01, 정답 판정, 동점 처리 버그 있음)

- 걸린 시간: **66분** (상한 50분).
- 시간을 쓴 곳: `entrySet` 문법을 몰라 검색, Map을 값으로 정렬하는 방법, `Math.min(2, pq.size())` 실수 찾기.

```java
import java.util.*;

class Solution {

    Map<String, PriorityQueue<int[]>> groupby;
    Map<String, Integer> sum;

    public int[] solution(String[] genres, int[] plays) {
        groupby = new HashMap<String, PriorityQueue<int[]>>();
        sum = new HashMap<String, Integer>();

        for (int i = 0; i < genres.length; i++) {
            String genre = genres[i];
            int c = sum.getOrDefault(genre, 0);
            sum.put(genre, c + plays[i]);

            // plays, index
            PriorityQueue pq = groupby.getOrDefault(genre, new PriorityQueue<int[]>(
                (a, b) -> b[0] - a[0]                       // ← 버그: 동점일 때 번호순 기준이 없음
            ));

            pq.offer(new int[]{plays[i], i});
            groupby.put(genre, pq);
        }

        TreeMap<Integer, String> rank = new TreeMap<Integer, String>(   // ← 합계가 키: 같으면 덮어써짐
            (a, b) -> b - a
        );
        for (Map.Entry<String, Integer> entry : sum.entrySet()) {
            rank.put(entry.getValue(), entry.getKey());
        }

        List<Integer> list = new ArrayList<Integer>();
        for (Map.Entry<Integer, String> entry : rank.entrySet()) {
            PriorityQueue<int[]> pq = groupby.get(entry.getValue());

            for (int i = 0; i < 2 && !pq.isEmpty(); i++) {
                int[] item = pq.poll();
                list.add(item[1]);
            }
        }

        int[] answer = new int[list.size()];
        for (int i = 0; i < list.size(); i++) {
            answer[i] = list.get(i);
        }

        return answer;
    }
}
```

## 해답 (고친 버전)

핵심: **장르별 합계와 노래 번호 목록을 Map에 모으고, 키 리스트를 값으로 정렬한다.** 시간: O(N log N).
(개념: `Concepts/06-toolbox.md` 3, 4장)

```java
import java.util.*;

class Solution {
    public int[] solution(String[] genres, int[] plays) {
        Map<String, Integer> sum = new HashMap<>();
        Map<String, List<Integer>> songs = new HashMap<>();
        for (int i = 0; i < genres.length; i++) {
            sum.merge(genres[i], plays[i], Integer::sum);
            songs.computeIfAbsent(genres[i], k -> new ArrayList<>()).add(i);
        }

        // 기준 1: 총 재생 횟수가 많은 장르 먼저
        List<String> order = new ArrayList<>(sum.keySet());
        order.sort((a, b) -> Integer.compare(sum.get(b), sum.get(a)));

        List<Integer> answer = new ArrayList<>();
        for (String genre : order) {
            List<Integer> list = songs.get(genre);
            // 기준 2: 재생 횟수 내림차순, 기준 3: 번호 오름차순
            list.sort((a, b) -> plays[a] != plays[b]
                    ? Integer.compare(plays[b], plays[a])
                    : Integer.compare(a, b));
            for (int i = 0; i < Math.min(2, list.size()); i++) answer.add(list.get(i));
        }
        return answer.stream().mapToInt(Integer::intValue).toArray();
    }
}
```

여기서는 리스트에서 꺼내기만 하고 지우지 않아 크기가 그대로다. 그래서 `Math.min(2, list.size())`를 써도 된다.

## note (오답노트)

### 잘한 점

- 장르별 합계와 장르별 노래를 나눠 모으는 구조를 바로 잡았다.
- 노래가 하나뿐인 장르를 `!pq.isEmpty()`로 처리했다.

### 1. 동점 기준을 빠뜨림 → 정답 판정을 받아도 틀린 코드

`PriorityQueue`는 비교 결과가 같을 때 **넣은 순서를 지켜 주지 않는다.**

```
genres = [pop, pop, pop], plays = [100, 100, 100]
내 코드: [0, 2]   정답: [0, 1]
```

PQ를 계속 쓴다면 비교자에 기준을 모두 넣는다.

```java
(a, b) -> a[0] != b[0] ? Integer.compare(b[0], a[0]) : Integer.compare(a[1], b[1])
```

- 코드를 쓰기 전에 문제의 정렬 기준을 모두 찾아 **번호를 매긴다**.
- 제출 전에 **값이 모두 같은 입력**을 넣어 본다.

### 2. Map을 값으로 정렬: TreeMap에 뒤집어 넣지 않는다

```java
rank.put(entry.getValue(), entry.getKey());   // △ 합계가 같은 장르가 있으면 하나가 사라짐

List<String> order = new ArrayList<>(sum.keySet());               // O 키를 리스트로 꺼내고
order.sort((a, b) -> Integer.compare(sum.get(b), sum.get(a)));    //   값으로 비교
```

- 이 문제는 "장르별 총 재생 횟수는 모두 다르다"는 조건이 있어 TreeMap도 맞는다. 그 조건이 없으면 틀린다.
- TreeMap은 **키로** 정렬하는 자료구조다. 값으로 정렬할 때는 키 리스트를 정렬한다.

### 3. `poll`하면서 `size()`를 조건에 쓰면 안 된다

```java
for (int i = 0; i < Math.min(2, pq.size()); i++) pq.poll();   // X 2개 있어도 1개만 꺼냄
for (int i = 0; i < 2 && !pq.isEmpty(); i++) pq.poll();       // O
```

- 조건은 매번 다시 계산된다. 2개일 때 하나를 꺼내면 `i = 1`, `size = 1`이 되어 멈춘다.
- 반복문 안에서 크기가 바뀌면 `isEmpty()`로 검사하거나, 크기를 반복 전에 변수에 담아 둔다.

### 4. 외울 Map 문법

```java
sum.merge(key, value, Integer::sum);                              // 합계 누적
songs.computeIfAbsent(key, k -> new ArrayList<>()).add(i);        // 그룹으로 모으기

for (Map.Entry<String, Integer> e : map.entrySet()) {             // 키와 값 함께 순회
    String key = e.getKey();
    int value = e.getValue();
}
```

- 순회는 `for (var e : map.entrySet())`로 줄여 쓸 수 있다 (Java 10 이상).

### 오늘 외울 것

1. 정렬 기준은 **전부 번호를 매겨** 비교자에 넣는다. PQ는 동점 순서를 보장하지 않는다.
2. Map을 값으로 정렬 → **`new ArrayList<>(map.keySet())` + `sort`**.
3. 크기가 바뀌는 반복문에서는 `size()` 대신 **`isEmpty()`**.
4. 모으기는 **`merge`**(합계)와 **`computeIfAbsent`**(그룹).
