# 14. 알림 시스템 설계 (Design a Notification System)

> **한 줄 요약**: 여러 서비스의 알림 요청을 한곳에서 받아 **큐에 쌓아 두고**, 채널마다 다른 외부 업체(APNs, FCM, SMS, 이메일)로 **잃어버리지 않게** 넘긴다.

알림을 기기까지 배달하는 일은 외부 업체가 합니다. 우리가 풀 문제는 "느리고, 가끔 실패하고, 결과도 다 알려 주지 않는 남의 서비스에 어떻게 안전하게 맡길까"입니다. `➕ 보충` 표시는 강의 자료에 없어 공식 문서나 일반적인 설계 방법으로 덧붙인 내용입니다.

## 한눈에 보기

| 순서 | 풀어야 할 문제 | 답 | 새로 생기는 고민 |
|:---:|---|---|---|
| 1 | 앱이 꺼진 기기에 어떻게 닿을까 | APNs, FCM 등 외부 업체에 맡긴다 | 업체마다 규칙이 다르다 |
| 2 | 어디로 보낼까 | 토큰, 전화번호, 이메일을 모아 둔다 | 토큰은 바뀌고 죽는다 |
| 3 | 서버 한 대가 밀리고, 죽으면 끝이다 | 채널별 큐 + 워커 | 큐에 넣기 전후로 잃거나 겹칠 수 있다 |
| 4 | 아무나, 아무 때나 보내면 안 된다 | 인증, 수신 설정, 빈도 제한 | 급한 알림은 예외가 필요하다 |
| 5 | 알림을 잃으면 안 된다 | 알림 로그 + 재시도 | 같은 알림이 두 번 갈 수 있다 |
| 6 | 두 번 보내고 싶지 않다 | 이벤트 ID로 중복 확인 | 그래도 완벽하게 막지는 못한다 |
| 7 | 잘 가고 있는지 모른다 | 큐 길이 감시, 이벤트 추적 | "보냄"은 "읽음"이 아니다 |

---

## 1. 요구사항

| 구분 | 요구사항 |
|---|---|
| 채널 | 푸시, SMS, 이메일 |
| 기기 | iOS, Android, 노트북/데스크톱 |
| 속도 | 약한 실시간(soft real-time). 빨리 보내되 조금 늦어도 된다 |
| 보내는 쪽 | 클라이언트 앱과 서버 양쪽 |
| 사용자 설정 | 받지 않겠다고 할 수 있다 (opt-out) |
| 규모 | 푸시 1,000만 건, SMS 100만 건, 이메일 500만 건 |

> 슬라이드의 규모에는 기간이 적혀 있지 않습니다. 여기서는 **하루** 기준으로 읽었습니다.

## 2. 규모 추정

| 채널 | 계산 | 평균 |
|---|---|---:|
| 푸시 | 1,000만 ÷ 86,400초 | 초당 약 116건 |
| 이메일 | 500만 ÷ 86,400초 | 초당 약 58건 |
| SMS | 100만 ÷ 86,400초 | 초당 약 12건 |
| 합계 | 1,600만 ÷ 86,400초 | **초당 약 185건** |

평균만 보면 어렵지 않은 양입니다.

> ➕ **보충: 진짜 문제는 평균이 아니라 순간입니다.** 알림은 고르게 나가지 않습니다. 전체 공지 1,000만 건을 10분 안에 보내려면 **초당 약 16,700건**으로, 푸시 평균의 144배입니다.
>
> 게다가 우리만 빠르다고 되지 않습니다. FCM의 기본 한도는 프로젝트당 **1분에 60만 건**입니다.[^fcmquota] 1,000만 건을 모두 FCM으로 보내면 아무리 서버를 늘려도 **최소 약 17분**이 걸립니다.

숫자가 알려 주는 것은 이렇습니다. **몰려온 요청을 받아 두었다가 업체가 허용하는 속도로 내보낼 장치가 필요합니다.** 뒤에 나올 큐가 그 역할을 합니다.

## 3. 채널: 배달은 남이 한다

**문제**: 앱이 꺼져 있으면 우리 서버와 연결도 없습니다. 어떻게 알림을 띄울까요?
**해결**: 기기의 운영체제가 연결해 둔 **푸시 서비스**에 부탁합니다. 우리 쪽을 **제공자(Provider)** 라고 부릅니다.

![알림 시스템이 APNs, FCM, SMS 업체, 이메일 업체를 거쳐 기기로 보내는 구조](images/14/01-channels.png)

| 채널 | 맡기는 곳 | 필요한 주소 |
|---|---|---|
| iOS 푸시 | APNs (Apple Push Notification service) | 단말 토큰 |
| Android 푸시 | FCM (Firebase Cloud Messaging) | 단말 토큰 |
| SMS | Twilio, Nexmo 같은 업체 | 전화번호 |
| 이메일 | SendGrid, Mailchimp 같은 업체 | 이메일 주소 |

**단말 토큰**은 "이 기기의 이 앱"을 가리키는 주소입니다. 같은 기기라도 앱마다 다릅니다.[^apnsreg]

- SMS는 푸시와 달리 **우리 앱이 없어도** 도착합니다. 강의 그림에는 SMS의 도착지가 "Mobile app"이라고 적혀 있지만, 우리 앱이 아니라 문자 앱입니다.
- Nexmo는 이름이 바뀌어 지금은 Vonage APIs입니다.[^vonage]

### 업체는 갈아 끼울 수 있어야 한다

강의는 외부 업체를 **쉽게 붙이고 뗄 수 있어야 한다**고 강조하며, 중국에서 FCM을 쓸 수 없는 경우를 예로 듭니다. FCM의 Android SDK는 Google Play 서비스가 있어야 동작하는데, 일부 지역에서 파는 기기에는 이것이 없습니다.[^play] 그런 곳에서는 다른 푸시 업체를 써야 하므로, 업체를 부르는 코드를 한 겹 감싸 둡니다.

> ➕ **보충: 요구사항의 노트북/데스크톱은?** 강의 설계는 노트북에 이메일만 보냅니다. 브라우저 알림도 필요하면 **웹 푸시** 표준(RFC 8030)[^webpush]을 다섯 번째 채널로 추가하면 됩니다. 채널별로 나눠 두는 구조의 장점입니다.

## 4. 연락처 모으기

보내려면 먼저 주소가 있어야 합니다. 이메일과 전화번호는 가입할 때 받고, 단말 토큰은 **앱이 푸시 서비스에서 받아 우리 서버로 올려 줍니다.**

![앱이 푸시 서비스에서 토큰을 받아 API 서버를 거쳐 DB에 저장하는 순서](images/14/02-contact-info.png)

토큰은 한 번 받고 끝이 아닙니다. 백업에서 복원하거나 운영체제를 다시 설치하면 바뀝니다. Apple은 토큰을 기기에 저장해 두고 재사용하지 말고, **앱을 켤 때마다 새로 받아** 서버로 보내라고 합니다.[^apnsreg]

### 테이블

한 사람이 휴대폰과 태블릿을 함께 쓸 수 있으므로 사용자와 단말은 **1:N**입니다.

| User | 타입 | | Device | 타입 |
|---|---|---|---|---|
| `user_id` | bigint | | `id` | bigint |
| `email` | varchar | | `user_id` | bigint |
| `country_code` | **varchar** | | `platform` `➕` | varchar |
| `phone_number` | **varchar** | | `device_token` | varchar |
| `created_at` | timestamp | | `last_logged_in_at` | timestamp |

> **강의와 다르게 쓴 부분**
> - 강의는 전화번호와 국가 코드를 `integer`로 둡니다. 하지만 `010-1234-5678`을 숫자로 저장하면 **맨 앞 0이 사라집니다.** 32비트 정수의 최댓값은 2,147,483,647이라 미국 번호 `4155552671`은 들어가지도 않습니다. 전화번호는 계산할 값이 아니므로 문자열로 둡니다. 국제 표준 형식(E.164)은 `+`로 시작하고 숫자는 최대 15자리입니다.[^e164]
> - `platform`을 추가했습니다. 이 값이 없으면 토큰을 APNs로 보낼지 FCM으로 보낼지 알 수 없습니다.

> ➕ **보충: 죽은 토큰을 치워야 합니다.** 앱을 지워도 우리 DB의 토큰은 그대로 남습니다.
> - 앱이 토큰을 올릴 때마다 시각을 갱신하고, 오래된 것은 지웁니다. FCM은 한 달 넘게 연결이 없는 기기를 오래된(stale) 것으로 보고, Android는 270일이면 만료시킵니다.[^fcmtoken]
> - 로그아웃하면 토큰과 사용자의 연결을 끊습니다. 그러지 않으면 다음에 그 기기를 쓰는 사람이 남의 알림을 받습니다.
> - **FCM의 주소 체계가 바뀌는 중입니다.** 2026년 12월 현재 FCM 문서는 등록 토큰 관련 API를 지원 중단 예정(deprecated)으로 표시하고, **Firebase 설치 ID(FID)** 로 옮기라고 안내합니다.[^fid] 이름은 달라져도 "기기 주소를 받아 서버에 저장하고 최신으로 유지한다"는 설계는 같습니다.

### 권한도 있어야 뜬다

> ➕ **보충**: 토큰이 있어도 사용자가 허락하지 않으면 알림이 보이지 않습니다. iOS는 배너나 소리를 쓰려면 권한을 받아야 하고, 권한 창은 **처음 요청할 때 한 번만** 뜹니다.[^iosperm] Android도 13부터 새로 설치한 앱은 알림이 기본으로 꺼져 있습니다.[^android13] 앱을 켜자마자 묻기보다, 사용자가 이유를 이해할 만한 순간에 묻는 편이 낫습니다.

## 5. 큰 그림: 한 대에서 큐 구조로

### 처음 모습: 알림 서버 한 대

보내는 쪽은 마이크로서비스일 수도, 정해진 시각에 도는 작업(cron)일 수도 있습니다. 모두 알림 서버 하나에 부탁합니다.

![알림 서버 한 대가 네 업체로 직접 보내는 구조](images/14/03-single-server.png)

| 문제 | 무슨 일이 생기나 |
|---|---|
| SPOF | 이 서버가 죽으면 모든 알림이 멈춘다 |
| 확장이 어렵다 | 조회, 작성, 전송이 한 덩어리라 필요한 부분만 늘릴 수 없다 |
| 병목 | 외부 업체 응답을 기다리는 동안 다른 알림까지 밀린다 |

> 슬라이드에는 이 자리에 "Easy to scale"이라고 적혀 있습니다. 앞뒤가 모두 단점(SPOF, 성능 병목)이므로 "확장하기 **어렵다**"로 읽었습니다.

### 고친 모습: 채널마다 큐와 워커

![알림 서버가 채널별 큐에 넣고 워커가 업체로 보내는 구조](images/14/04-queues.png)

| 부품 | 하는 일 |
|---|---|
| 알림 서버 | 요청을 확인하고 큐에 넣는다. 여러 대로 늘린다 |
| 캐시 | 사용자, 단말, 템플릿처럼 자주 읽는 정보를 담아 DB 조회를 줄인다 |
| 큐 | 받는 일과 보내는 일을 떼어 놓는다. 몰려온 요청을 쌓아 둔다 |
| 워커 | 큐에서 꺼내 외부 업체로 보낸다 |

**큐를 채널마다 나누는 이유**가 중요합니다. SMS 업체가 멈추면 SMS 큐만 쌓이고, 푸시와 이메일은 그대로 나갑니다. 큐 하나를 함께 쓰면 밀린 SMS 때문에 모두 기다립니다.

큐의 기본 개념은 [1장](1_Scale_from_zero_to_millions_of_users.md)에 있습니다.

> ➕ **보충: 요청 API의 예**
>
> ```
> POST /v1/notifications
> {
>   "event_id": "order-42-shipped",
>   "user_id": 123,
>   "category": "delivery",
>   "template": "order_shipped",
>   "params": { "name": "민수", "order_no": "42" }
> }
> → 202 Accepted
> ```
>
> `200 OK`가 아니라 `202 Accepted`(접수했지만 처리는 아직)를 돌려주는 것이 어울립니다. 부르는 쪽은 토큰이나 전화번호를 몰라도 됩니다. `event_id`는 8절의 중복 확인에 씁니다.

## 6. 보내기 전에 확인할 것

![인증, 검증, 수신 설정, 빈도 제한을 차례로 통과해야 큐에 들어가는 흐름](images/14/05-gate.png)

### ① 인증: appKey와 appSecret

알림 API가 열려 있으면 누구나 우리 이름으로 스팸을 보낼 수 있습니다. 서비스마다 **appKey**(누구인지)와 **appSecret**(본인이 맞는지)을 발급하고, 확인된 서비스의 요청만 받습니다.

> ➕ **보충**: appSecret을 모바일 앱 안에 넣으면 안 됩니다. 앱은 누구나 뜯어볼 수 있습니다. 앱에서 시작되는 알림도 우리 서버를 거쳐 보냅니다. 우리가 업체를 부를 때 쓰는 인증은 별개입니다. APNs는 최소 한 시간에 한 번 갱신하는 토큰을,[^apnstok] FCM은 수명이 짧은 OAuth 2.0 토큰을 씁니다.[^fcmv1]

### ② 검증

이메일 형식이 맞는지, 보낼 단말이 있는지 등을 봅니다. 어차피 실패할 알림을 큐에 넣지 않으려는 것입니다.

### ③ 수신 설정

| `noti_settings` | 타입 | 뜻 |
|---|---|---|
| `user_id` | bigint | 누가 |
| `channel_id` | varchar | 푸시, 이메일, SMS 중 무엇을 |
| `category` `➕` | varchar | 배송, 광고, 댓글 중 무엇을 |
| `opt_in` | boolean | 받겠다고 했나 |

강의는 "세밀한 설정"을 말하지만 표에는 채널만 있습니다. 채널만으로는 "광고 푸시는 끄고 배송 푸시는 받기"를 할 수 없어 `category`를 추가했습니다.

> ➕ **보충: 채널마다 지켜야 할 규칙이 따로 있습니다.**
> - **이메일**: Gmail은 Gmail 계정으로 하루 5,000건 넘게 보내는 발신자에게 광고성, 구독 메일의 **원클릭 수신 거부**를 요구하고, 스팸 신고율을 0.3% 미만으로 유지하라고 합니다.[^gmail]
> - **한국의 야간 광고**: 정보통신망법 제50조 제3항은 오후 9시부터 다음 날 오전 8시까지 광고성 정보를 보내려면 **별도의 사전 동의**를 받도록 합니다. 시행령으로 정한 매체는 예외입니다.[^law] 2024년 7월 시행본으로 확인한 내용이니 실제로 적용할 때는 현행 조문을 확인하세요.
> - 큐에서 오래 기다렸다면 그 사이 사용자가 수신을 껐을 수도 있습니다. 광고처럼 민감한 알림은 **보내기 직전에 한 번 더** 확인합니다.

### ④ 빈도 제한

알림이 너무 많으면 사용자는 알림을 꺼 버립니다. 한 번 꺼지면 정작 중요한 알림도 전할 수 없습니다. 세는 방법은 [5. 처리율 제한 장치](5_Design_a_rate_limiter.md)에서 다룹니다.

> ➕ **보충: 제한은 두 종류입니다.** 목적이 달라 따로 둡니다.
>
> | | 사용자 보호 | 업체 한도 준수 |
> |---|---|---|
> | 예 | 한 사람에게 광고는 하루 2건 | FCM으로 1분에 60만 건 |
> | 위치 | 큐에 넣기 전 | 워커가 보내기 직전 |
> | 넘으면 | 버리거나 묶어 보낸다 | 버리지 않고 **기다렸다** 보낸다 |

### 템플릿: 틀은 하나, 값만 바꾼다

비슷한 알림을 매번 새로 쓰면 말투가 제각각이고 실수도 생깁니다. 틀을 저장해 두고 값만 채웁니다.

```
{name}님, 주문 {order_no} 상품이 출발했어요.
→ 민수님, 주문 42 상품이 출발했어요.
```

> ➕ **보충**: 채운 결과가 채널의 크기 제한을 넘지 않는지도 봅니다. APNs 일반 알림의 본문은 최대 4KB입니다.[^apnssend]

### ➕ 보충: 급한 알림은 줄을 따로 세운다

광고 1,000만 건 뒤에 로그인 인증번호가 줄을 서면, 번호가 도착했을 때는 이미 만료된 뒤입니다. 채널로 나눈 큐를 **급한 정도로 한 번 더** 나눕니다.

![인증번호와 광고를 다른 큐와 워커로 나눈 구조](images/14/09-priority.png)

인증번호에는 광고용 빈도 제한도 적용하지 않습니다. 대신 악용을 막는 별도의 한도를 둡니다.

## 7. 잃어버리지 않기

강의의 원칙은 이렇습니다. **알림은 늦거나 순서가 바뀌어도 되지만, 사라지면 안 된다.**

### 알림 로그에 남긴다

강의는 워커가 보내면서 **알림 로그**(Notification Log) DB에 기록하게 합니다. 그런데 워커만 기록하면, 알림 서버가 요청을 받고 **큐에 넣기 전에 죽은** 알림은 흔적도 없습니다.

> ➕ **보충: 큐보다 로그에 먼저 저장합니다.**
>
> ![로그에 대기 상태로 먼저 저장하고 큐에 넣으며 오래된 대기를 다시 넣는 순서](images/14/06-log-first.png)
>
> "접수했음"은 저장한 **뒤에** 돌려줍니다. 로그에 오래 남은 "대기"를 찾아 다시 넣으면 잃어버리지 않습니다. DB 저장과 큐 넣기를 따로 하면 한쪽만 성공할 수 있는데, 이 틈을 메우는 방법이 **아웃박스 패턴**입니다.[^outbox] 자세한 설명은 [10장](10_Design_microservices.md)에 있습니다.

### 실패하면 다시 보낸다

외부 업체가 오류를 돌려주면 다시 큐에 넣습니다. 다만 **모든 실패를 재시도하면 안 됩니다.** 앱을 지운 기기에는 백 번 보내도 가지 않습니다.

![응답에 따라 기록, 중단, 재시도, 실패 보관으로 나뉘는 흐름](images/14/08-retry.png)

> ➕ **보충: 업체 문서가 말하는 재시도 기준**
>
> | 상황 | APNs[^apnsresp] | FCM[^fcmerr][^fcmscale] | 할 일 |
> |---|---|---|---|
> | 죽은 토큰 | `410` | `404 UNREGISTERED` | 토큰 삭제, 재시도 안 함 |
> | 잘못된 요청 | 대부분의 `4xx` | `400` | 원인을 고친다. 그대로 재시도 안 함 |
> | 너무 많이 보냄 | `429` | `429` | 기다렸다 재시도. FCM은 `retry-after`를 따르고, 없으면 최소 60초부터 |
> | 업체 장애 | `5xx`, 15분 뒤 | `5xx`, 최소 10초 뒤부터 | 간격을 늘리며 재시도 |
>
> - 간격은 1초, 2초, 4초처럼 늘리고(**지수 백오프**), 거기에 무작위 시간(**지터**)을 더합니다. 실패한 워커들이 같은 순간에 다시 몰리지 않게 하려는 것입니다.[^backoff]
> - 여러 번 실패한 알림은 **DLQ(Dead Letter Queue, 실패 보관 큐)** 로 옮겨 사람이 원인을 봅니다.[^dlq] 계속 큐에 두면 멀쩡한 알림까지 밀립니다.
> - **늦으면 쓸모없는 알림은 재시도보다 포기가 낫습니다.** 3분짜리 인증번호를 10분 뒤에 보내면 혼란만 줍니다.

## 8. 두 번 보내지 않기

재시도를 넣는 순간 **같은 알림이 두 번 갈 수 있습니다.** 아래는 누구도 잘못하지 않았는데 생기는 중복입니다.

![워커가 보낸 뒤 기록 직전에 죽어 다른 워커가 또 보내는 순서](images/14/07-duplicate.png)

강의의 답은 **이벤트 ID 확인**입니다. 이미 처리한 ID면 버리고, 처음 보는 ID면 보냅니다. 이렇게 하면 큐가 같은 메시지를 두 번 주거나 서비스가 요청을 두 번 보낸 **대부분의 중복**을 막습니다.

### "정확히 한 번"은 왜 어려울까

> **강의와 다르게 쓴 부분**: 슬라이드는 이벤트 ID 확인을 "Exactly once(정확히 한 번)" 아래에 적었습니다. 하지만 위 그림의 중복은 이 방법으로도 막지 못합니다. **"외부로 보내기"와 "보냈다고 기록하기"를 한 번에 묶을 수 없기** 때문입니다. 둘 사이에 죽으면 다음 워커는 보냈는지 알 수 없습니다.

| 기록하는 때 | 그 사이에 죽으면 | 결과 |
|---|---|---|
| 보내기 **전**에 기록 | 보내지 않았는데 보냈다고 남는다 | **잃는다** |
| 보낸 **뒤**에 기록 | 보냈는데 안 보냈다고 남는다 | **두 번 간다** |

둘 중 하나를 골라야 합니다. "사라지면 안 된다"가 원칙이므로 **보낸 뒤에 기록하고, 드문 중복은 받아들입니다.**

> ➕ **보충: 남은 중복을 더 줄이려면**
> - 이벤트 ID는 **요청하는 서비스가** 만들어야 합니다. 알림 서버가 만들면 서비스가 다시 보낸 같은 요청이 새 알림으로 보입니다.
> - 확인 단위는 `event_id` + 채널 + 단말입니다. `event_id`만 보면 휴대폰에 보낸 뒤 태블릿에는 보내지 않게 됩니다.
> - 두 워커가 동시에 확인하면 둘 다 "처음"으로 볼 수 있습니다. UNIQUE 제약이나 조건부 갱신으로 한 워커만 맡게 합니다.
> - APNs에는 같은 `apns-collapse-id`를 붙여 보냅니다. 알림 여러 개가 사용자에게 **하나로 합쳐져** 보입니다.[^apnssend]

### ➕ 보충: 업체도 배달을 약속하지 않는다

우리가 완벽해도 마지막 구간은 업체의 몫입니다. APNs는 스스로를 **최선을 다할 뿐인(best-effort)** 서비스라고 설명합니다.[^apnssend]

- 순서가 바뀔 수 있습니다.
- 기기가 꺼져 있으면 보관했다가 보내지만, **앱마다 하나만** 보관합니다. 꺼진 동안 알림 3개를 보내면 대개 마지막 하나만 도착합니다.
- 보관 기간에도 끝이 있습니다. APNs는 최대 30일, FCM은 기본 4주입니다.[^apnssend][^fcmttl]

그래서 꼭 봐야 하는 내용은 푸시에만 담지 않습니다. 앱 안의 **알림함**에도 저장해 두고, 푸시는 "새 소식이 있다"고 알려 주는 용도로 씁니다.

## 9. 잘 가고 있는지 보기

### 큐에 쌓인 개수

가장 먼저 볼 지표는 **큐에 남은 알림 수**입니다. 계속 늘면 워커가 따라가지 못한다는 뜻이므로 워커를 늘립니다.

> ➕ **보충**
> - **가장 오래된 알림이 기다린 시간**도 함께 봅니다. 1만 건이 쌓여도 10초면 빠질 수 있고, 100건뿐이어도 한 시간째 멈춰 있을 수 있습니다. Amazon SQS는 두 지표를 모두 제공합니다.[^sqsmetric]
> - **원인이 업체 쪽이면 워커를 늘려도 소용없습니다.** 429가 늘고 있다면 오히려 더 나빠집니다. 오류율을 같이 봅니다.

### 이벤트 추적

알림마다 어디까지 갔는지 기록해 분석 서비스로 모읍니다. 강의는 대기, 보냄, 클릭을 모으고, 도착과 실패는 `➕ 보충`입니다.

![대기, 보냄, 도착, 클릭과 실패로 이어지는 알림 상태](images/14/10-tracking.png)

> 슬라이드의 "Send **spending**"은 "Send **pending**"(보내기 대기)의 오타로 읽었습니다.

| 이 숫자가 나쁘면 | 의심할 것 |
|---|---|
| 보냄 ÷ 대기 | 워커, 업체 장애, 죽은 토큰 |
| 도착 ÷ 보냄 | 꺼진 기기, 잘못된 번호, 스팸 처리 |
| 클릭 ÷ 도착 | 내용이나 시간대가 맞지 않음 |
| 수신 거부가 늘어남 | 너무 자주 보냄 |

> ➕ **보충: "보냄"을 "도착"으로 읽지 마세요.** 업체의 성공 응답은 접수했다는 뜻입니다. SMS는 업체의 상태 콜백[^twilio]으로 도착 여부를 따로 받습니다. **이메일을 열었는지**도 정확하지 않습니다. Apple 메일의 개인정보 보호 기능은 발신자가 열람 여부를 알지 못하게 합니다.[^mpp] 그래서 클릭이 더 믿을 만한 지표입니다.

---

## 헷갈리기 쉬운 점

| 오해 | 실제 |
|---|---|
| 우리 서버가 기기에 직접 푸시한다 | APNs, FCM에 부탁한다. 마지막 배달은 업체가 한다 |
| 업체가 성공이라고 했으니 도착했다 | 접수했다는 뜻이다. 기기가 꺼져 있을 수 있다 |
| 이벤트 ID만 확인하면 정확히 한 번 간다 | 대부분의 중복을 막을 뿐이다. 보낸 직후 죽으면 두 번 갈 수 있다 |
| 실패하면 무조건 재시도한다 | 죽은 토큰이나 잘못된 요청은 다시 보내도 실패한다 |
| 큐를 두면 알림이 빨라진다 | 요청에 대한 응답이 빨라진다. 배달 자체는 조금 늦어질 수 있다 |
| 큐가 쌓이면 워커를 늘리면 된다 | 업체 한도에 걸린 것이면 소용없다 |

## 완성된 그림

![알림 서버, 로그, 큐, 워커, 외부 업체, 분석 서비스를 합친 전체 구조](images/14/11-overview.png)

채널별 큐와 워커는 하나로 묶어 그렸고, 급한 큐를 나누는 부분은 뺐습니다. 로그에 먼저 저장하는 ①과 DLQ는 `➕ 보충`입니다. 캐시는 DB 앞에 두고 [1장의 cache-aside](1_Scale_from_zero_to_millions_of_users.md)처럼 씁니다.

## 복습 질문

먼저 답해 보고 펼쳐 보세요.

<details>
<summary>1. 큐를 하나만 두지 않고 채널마다 나누는 이유는?</summary>

한 업체의 장애가 다른 채널로 번지지 않게 하려는 것입니다. SMS 업체가 멈춰도 SMS 큐만 쌓이고 푸시와 이메일은 계속 나갑니다. 채널마다 필요한 만큼 워커를 따로 늘릴 수도 있습니다.
</details>

<details>
<summary>2. APNs가 410을 돌려줬다. 재시도해야 할까?</summary>

하지 않습니다. 그 토큰이 더는 유효하지 않다는 뜻이라 다시 보내도 실패합니다. DB에서 토큰을 지웁니다. 사용자가 앱을 다시 설치해 켜면 앱이 토큰을 새로 올려 줍니다.
</details>

<details>
<summary>3. 이벤트 ID로 중복을 확인하는데도 같은 알림이 두 번 갔다. 어떻게 된 걸까?</summary>

워커가 업체로 보낸 직후, "보냄"을 기록하기 전에 죽었을 수 있습니다. 다음 워커는 기록이 없으니 다시 보냅니다. 보내기 전에 기록하면 중복은 줄지만, 이번에는 보내지 않은 알림이 사라질 수 있습니다.
</details>

<details>
<summary>4. 광고 1,000만 건을 보내는 동안 로그인 인증번호가 늦어졌다. 어떻게 고칠까?</summary>

급한 알림용 큐와 워커를 따로 둡니다. 업체 한도도 함께 쓰므로, 광고 워커의 전송 속도를 제한해 인증번호가 쓸 몫을 남겨 둡니다. 인증번호는 유효 시간이 지나면 재시도하지 않고 버립니다.
</details>

<details>
<summary>5. 큐 길이가 계속 늘어서 워커를 두 배로 늘렸는데 그대로다. 무엇을 볼까?</summary>

업체의 응답을 봅니다. 429가 많다면 업체 한도에 걸린 것이라 워커를 늘리면 오류만 늘어납니다. 전송 속도를 한도에 맞추고, 필요하면 한도 증가를 요청합니다. 업체의 응답이 느려졌거나 5xx를 내고 있을 수도 있습니다.
</details>

## 참고 자료

강의 자료 「Design a Notification System」을 바탕으로 했고, 아래 문서로 내용을 확인했습니다. (확인일: 2026-12-28)

[^fcmquota]: [Firebase – FCM Throttling and Quotas](https://firebase.google.com/docs/cloud-messaging/throttling-and-quotas)
[^apnsreg]: [Apple – Registering your app with APNs](https://developer.apple.com/documentation/usernotifications/registering-your-app-with-apns)
[^vonage]: [Vonage – Nexmo is now Vonage APIs](https://www.vonage.ca/fr/communications-apis/campaigns/nexmo-is-now-vonage-apis)
[^play]: [Firebase – Dependencies of Firebase Android SDKs on Google Play services](https://firebase.google.com/docs/android/android-play-services)
[^webpush]: [RFC 8030 – Generic Event Delivery Using HTTP Push](https://www.rfc-editor.org/rfc/rfc8030.html)
[^e164]: [Twilio – What is E.164?](https://www.twilio.com/docs/glossary/what-e164)
[^fcmtoken]: [Firebase – Best practices for FCM registration management](https://firebase.google.com/docs/cloud-messaging/manage-tokens)
[^fid]: [Firebase – Migrate from registration tokens to FIDs](https://firebase.google.com/docs/cloud-messaging/migrate/tokens-to-fids)
[^iosperm]: [Apple – Asking permission to use notifications](https://developer.apple.com/documentation/usernotifications/asking-permission-to-use-notifications)
[^android13]: [Android – Notification runtime permission](https://developer.android.com/develop/ui/views/notifications/notification-permission)
[^apnstok]: [Apple – Establishing a token-based connection to APNs](https://developer.apple.com/documentation/usernotifications/establishing-a-token-based-connection-to-apns)
[^fcmv1]: [Firebase – Send a message using FCM HTTP v1 API](https://firebase.google.com/docs/cloud-messaging/send/v1-api)
[^gmail]: [Google – Email sender guidelines](https://support.google.com/a/answer/81126)
[^law]: [정보통신망법 제50조 (2024-07-24 시행본, CaseNote)](https://casenote.kr/법령/정보통신망_이용촉진_및_정보보호_등에_관한_법률/제50조)
[^apnssend]: [Apple – Sending notification requests to APNs](https://developer.apple.com/documentation/usernotifications/sending-notification-requests-to-apns)
[^outbox]: [AWS – Transactional outbox pattern](https://docs.aws.amazon.com/prescriptive-guidance/latest/cloud-design-patterns/transactional-outbox.html)
[^apnsresp]: [Apple – Handling notification responses from APNs](https://developer.apple.com/documentation/usernotifications/handling-notification-responses-from-apns)
[^fcmerr]: [Firebase – FCM error codes](https://firebase.google.com/docs/cloud-messaging/error-codes)
[^fcmscale]: [Firebase – Best practices when sending FCM messages at scale](https://firebase.google.com/docs/cloud-messaging/scale-fcm)
[^backoff]: [AWS – Timeouts, retries, and backoff with jitter](https://aws.amazon.com/builders-library/timeouts-retries-and-backoff-with-jitter/)
[^dlq]: [Amazon SQS – Using dead-letter queues](https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/sqs-dead-letter-queues.html)
[^fcmttl]: [Firebase – Set message lifespan](https://firebase.google.com/docs/cloud-messaging/customize-messages/setting-message-lifespan)
[^sqsmetric]: [Amazon SQS – Available CloudWatch metrics](https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/sqs-available-cloudwatch-metrics.html)
[^twilio]: [Twilio – Track the message status of outbound messages](https://www.twilio.com/docs/messaging/guides/track-outbound-message-status)
[^mpp]: [Apple – Use Mail Privacy Protection on iPhone](https://support.apple.com/guide/iphone/use-mail-privacy-protection-iphf084865c7/ios)
