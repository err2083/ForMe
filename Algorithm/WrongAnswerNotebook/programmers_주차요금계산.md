# 주차 요금 계산 (Lv2)

## 문제

<https://school.programmers.co.kr/learn/courses/30/lessons/92341>

- 차량별 누적 주차 시간 → 기본/단위 요금으로 계산
- 출차 기록이 없으면 23:59 출차로 간주
- 차량 번호 오름차순으로 반환
- 초과 시간이 단위 시간으로 나누어떨어지지 않으면 **올림**

## 내 풀이 (2026-12-15, 정답)

```java
import java.util.*;

class Solution {
    public int[] solution(int[] fees, String[] records) {
        ParkingCalulator parkingCalulator = new ParkingCalulator();

        // 1. map 으로 만든다
        Map<String, List<ParkingStatus>> map = convertMap(records);
        Fees fee = new Fees(fees);
        // 2. key 순회하여 계산한다
        List<String> keys = map.keySet().stream().sorted().toList();
        int[] answer = new int[keys.size()];
        for (int i = 0; i < keys.size(); i++) {
            answer[i] = parkingCalulator.calulate(map.get(keys.get(i)), fee);
        }

        return answer;
    }

    private Map<String, List<ParkingStatus>> convertMap(String[] records) {
        Map<String, List<ParkingStatus>> map = new HashMap();

        for (int i = 0; i < records.length; i++) {
            String[] split = records[i].split(" ");

            List<ParkingStatus> list = map.getOrDefault(split[1], new ArrayList<>());
            list.add(new ParkingStatus(split[0], split[2]));

            map.put(split[1], list);
        }

        return map;
    }

    class ParkingStatus {
        private String time;
        private Status status;
        public enum Status {IN, OUT}

        public ParkingStatus(String time, String status) {
            this.time = time;
            this.status = Status.valueOf(status);
        }
        public Status getStatus() { return status; }
        public String getTime() { return time; }
    }

    class Fees {
        private int baseTime;
        private int baseFee;
        private int oTime;
        private int oFee;

        public Fees(int[] fees) {
            this.baseTime = fees[0];
            this.baseFee = fees[1];
            this.oTime = fees[2];
            this.oFee = fees[3];
        }
        public int getBaseTime() { return baseTime; }
        public int getBaseFee() { return baseFee; }
        public int getOTime() { return oTime; }
        public int getOFee() { return oFee; }
    }

    class ParkingCalulator {

        public int calulate(List<ParkingStatus> parkingStatus, Fees fees) {
            int ref = 0;
            int size = parkingStatus.size();
            int time = 0;
            for (int i = 0; i < size; i = i + 2) {
                ParkingStatus in;
                ParkingStatus out;
                if (i + 1 >= size) {
                    in = parkingStatus.get(i);
                    out = new ParkingStatus("23:59", "OUT");
                } else {
                    in = parkingStatus.get(i);
                    out = parkingStatus.get(i + 1);
                }
                int inTime = convertTime(in.getTime());
                int outTime = convertTime(out.getTime());
                time += outTime - inTime;
            }

            if (time <= fees.getBaseTime()) {
                ref = fees.getBaseFee();
            } else {
                ref = fees.getBaseFee() + (int)Math.ceil((time - fees.getBaseTime()) / fees.getOTime()) * fees.getOFee();
                if ((time - fees.getBaseTime()) % fees.getOTime() > 0) {
                    ref += fees.getOFee();
                }
            }
            return ref;
        }

        private int convertTime(String time) {
            String[] split = time.split(":");
            String hour = split[0];
            String min = split[1];
            return Integer.valueOf(hour) * 60 + Integer.valueOf(min);
        }
    }
}
```

## 해답 (모범 답안)

핵심: **입차 시각 Map + 누적 시간 Map** 두 개.
출차 때 `inTime.remove()` 로 꺼내 빼고, 끝까지 `inTime` 에 남은 차 = 출차 기록 없는 차.
리스트로 IN/OUT 짝 맞출 필요가 없다.

```java
import java.util.*;

class Solution {
    public int[] solution(int[] fees, String[] records) {
        Map<String, Integer> inTime = new HashMap<>();
        Map<String, Integer> total = new TreeMap<>();   // 차량번호 자동 정렬

        for (String r : records) {
            String[] p = r.split(" ");
            int t = toMin(p[0]);
            if (p[2].equals("IN")) {
                inTime.put(p[1], t);
            } else {
                total.merge(p[1], t - inTime.remove(p[1]), Integer::sum);
            }
        }
        // 출차 기록 없는 차 → 23:59 출차
        for (Map.Entry<String, Integer> e : inTime.entrySet()) {
            total.merge(e.getKey(), 23 * 60 + 59 - e.getValue(), Integer::sum);
        }

        int[] answer = new int[total.size()];
        int i = 0;
        for (int time : total.values()) answer[i++] = calc(time, fees);
        return answer;
    }

    int toMin(String hhmm) {
        String[] p = hhmm.split(":");
        return Integer.parseInt(p[0]) * 60 + Integer.parseInt(p[1]);
    }

    int calc(int time, int[] fees) {
        if (time <= fees[0]) return fees[1];
        return fees[1] + (time - fees[0] + fees[2] - 1) / fees[2] * fees[3];
    }
}
```

## note (오답노트)

### 1. `Math.ceil` 이 동작하지 않았다 — int 나눗셈은 이미 버림

```java
Math.ceil(7 / 3)            // 7/3 = 2 (int) → ceil(2.0) = 2  X
Math.ceil((double) 7 / 3)   // 2.333 → 3.0                  O
(7 + 3 - 1) / 3             // 3  정수 올림 공식 (추천)       O
```

- 내 코드는 아래 `% > 0` 보정 덕분에 우연히 정답. 같은 일을 두 번 한 셈.
- **정수 올림은 `(a + b - 1) / b` 로 외운다.** double 오차도 없음.

### 2. non-static inner class 안의 enum → Java 15 이하 컴파일 에러

```java
class Solution {
    class ParkingStatus {                 // inner class (static 아님)
        public enum Status {IN, OUT}      // enum 은 암묵적 static → Java 16 미만 X
    }
}
```

- Java 16 (JEP 395) 부터 inner class 에 static 멤버 허용.
- 헬퍼 클래스를 만든다면 **`static class`** 로 선언하는 습관.

### 3. `.toList()` 는 Java 16+

- 버전 모르면 `.collect(Collectors.toList())`.
- 정렬된 키가 필요하면 아예 **`TreeMap`** 을 쓰면 정렬 코드가 사라진다.

### 4. 문법 교체표

| 내 코드 | 바꿀 코드 | 이유 |
|---|---|---|
| `new HashMap()` | `new HashMap<>()` | `<>` 빠지면 raw type → 경고, 타입 체크 꺼짐 |
| `Integer.valueOf(s)` | `Integer.parseInt(s)` | valueOf 는 `Integer` 객체, parseInt 는 `int` |
| `getOrDefault` → `add` → `put` | `map.computeIfAbsent(k, x -> new ArrayList<>()).add(v);` | Map 에 List 쌓기 관용구 |
| `keySet().stream().sorted()` | `new TreeMap<>()` | 키 자동 정렬 |
| `get` → `+` → `put` | `map.merge(k, v, Integer::sum)` | 없으면 v, 있으면 기존값 + v |
| `Calulator` | `Calculator` | 오타 |

```java
// merge: 누적합
Map<String, Integer> m = new HashMap<>();
m.merge("A", 10, Integer::sum);   // {A=10}
m.merge("A", 5, Integer::sum);    // {A=15}

// computeIfAbsent: Map<K, List<V>> 에 값 추가
Map<String, List<Integer>> g = new HashMap<>();
g.computeIfAbsent("A", k -> new ArrayList<>()).add(1);

// remove 는 지운 값을 반환한다 (꺼내면서 삭제)
int in = inTime.remove(car);

// Map 순회
for (Map.Entry<String, Integer> e : map.entrySet()) {
    e.getKey(); e.getValue();
}
```

### 5. 시험용 관점: 과설계

- Fees / ParkingStatus / Calculator 클래스 + getter + enum → 타이핑 시간 ↑, 컴파일 에러 지점 ↑.
- `Status` enum 은 만들고 **한 번도 안 씀** (IN/OUT 순서에 의존해 짝 맞춤).
- AI·검색 금지 180분 2문제 시험에서는 **Map 2개 + 헬퍼 메서드 2개** 수준이 적당.

#### 구조화 vs 의식(ceremony) 구분

| 부분 | 판정 |
|---|---|
| `convertTime`, `calculate` 메서드 분리 | **좋은 구조화** — 읽기 쉽고 비용 거의 0 |
| `Fees` 클래스 + getter 4개 | `fees[0]` 에 이름 붙인 정도, 비용 대비 이득 적음 |
| `Status` enum | 만들고 안 씀 |
| `List<ParkingStatus>` 로 짝 맞추기 | 구조가 오히려 더 단순한 풀이(Map 2개)를 가림 |

- 시험은 **테스트 케이스 통과**로 채점 → 구조는 점수 없고 비용(시간, 컴파일 에러, 갈아엎기 어려움)만 있다.
- 알고리즘 면접에서 보는 건 클래스 구조가 아니라 **모델링·복잡도·엣지 케이스 설명**.
  - 예: "출차 없는 차는 입차 Map 에 남으니 마지막에 23:59 로 정산했다."

#### 시험용 코드 기준 (메서드는 쪼개고, 클래스는 필요할 때만)

1. **메서드 분리는 적극적으로** — `toMin()`, `calc()`, `isValid()` 처럼 이름이 곧 설명.
2. **클래스는 상태 묶음이 필요할 때만**, 그리고 반드시 `static class`.
   - 예: PQ 에 넣을 노드, BFS 상태(x, y, 거리, 남은 횟수) 등 `int[]` 로 헷갈릴 때.
3. **getter / enum / 생성자 주입 X** — 필드 직접 접근으로 충분.
4. **면접용 설계는 시험 후 복기 때 따로** — "실무라면 이렇게" 리팩터링 버전을 만들어 둔다.
   - 면접 멘트: "시험에선 시간 제약 때문에 단순하게 짰고, 실무라면 요금 정책을 분리해 정책 변경에 대응하게 하겠다."
   - 상황에 맞게 판단하는 것 자체가 시니어다운 답변.

> 구조화 습관은 장점이다. 버리지 말고, **시험에서는 메서드 수준까지만** 쓴다.

### 오늘 외울 것

1. `(a + b - 1) / b` — 정수 올림
2. `Integer.parseInt`
3. `map.merge(k, v, Integer::sum)`
4. `map.computeIfAbsent(k, x -> new ArrayList<>()).add(v)`
5. `TreeMap` 키 정렬 / `for (Map.Entry<K, V> e : map.entrySet())`
