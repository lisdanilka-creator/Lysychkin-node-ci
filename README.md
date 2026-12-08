# Практичне заняття 12

**Тема:** автоматичне створення інфраструктури й деплой через Terraform і GitHub Actions.  
**Виконав:** Лисичкін Даніїл Олександрович, КН-34.  
**Репозиторій:** https://github.com/lisdanilka-creator/Lysychkin-node-ci

[![CI](https://github.com/lisdanilka-creator/Lysychkin-node-ci/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/lisdanilka-creator/Lysychkin-node-ci/actions/workflows/ci.yml)

Проєкт розширює попередній Node.js CI: Terraform описує EC2 та його мережу,
Docker пакує HTTP-сервер, GitHub Actions перевіряє код і конфігурацію,
публікує образ у GHCR та виконує SSH-деплой після налаштування EC2.

**Стан реального запуску AWS дивись окремо від CI:** job `Check EC2 deployment configuration`
перевіряє наявність потрібних секретів, а job `Deploy to the Terraform EC2 instance`
виконується лише після їх налаштування. Пропущений job деплою означає, що
**запуск на EC2 ще не виконано**. Успішні mock-тести Terraform перевіряють план без AWS
і не є підтвердженням створення реального сервера.

Файли для перевірки викладачем доступні в корені репозиторію:

- [terraform/](terraform/): `main.tf`, `variables.tf`, `outputs.tf`, `terraform.tfvars`;
- [.github/workflows/ci.yml](.github/workflows/ci.yml): перевірки, Docker/GHCR і EC2-деплой;
- [Actions](https://github.com/lisdanilka-creator/Lysychkin-node-ci/actions): фактичні запуски;
- [docs/VALIDATION.md](docs/VALIDATION.md): способи перевірки й межі результатів.

За умовою викладачеві потрібно надіслати **посилання на репозиторій з опублікованим кодом**
та підтвердженням справжнього запуску AWS. Приватні ключі, state і credentials у Git не зберігаються.

## Що реалізовано

| Компонент | Призначення |
| --- | --- |
| `index.js`, `build.js`, `public/index.html` | Node.js сервер: сторінка `/`, стан і SHA версії `/health`; порт 3000 |
| `Dockerfile` | Дві стадії збірки; виконання від користувача `node`; перевірка стану контейнера |
| `terraform/main.tf` | Окрема VPC, публічна підмережа, Internet Gateway, маршрути, Security Group, EC2 |
| `terraform/variables.tf` | Регіон, AMI, тип інстансу, EC2 Key Pair, локальний шлях до ключа, CIDR |
| `terraform/outputs.tf` | `instance_ip`, ID інстансу, URL застосунку та команда SSH |
| `terraform/terraform.tfvars` | Опубліковані базові значення без секретів, відповідно до вимог завдання |
| `terraform/terraform.tfvars.example` | Приклад для локального `terraform.auto.tfvars`, який Git ігнорує |
| `terraform/user_data.sh` | Автоматичне встановлення і запуск Docker на Amazon Linux 2023 |
| `terraform/.terraform.lock.hcl` | Зафіксована версія і контрольні суми AWS-провайдера |
| `.github/workflows/ci.yml` | Перевірки → збірка Docker → GHCR → SSH → EC2 |
| `scripts/deploy.sh` | Завантаження точного образу, health check, відновлення попереднього контейнера при помилці |
| `.gitignore`, `.dockerignore` | Виключення ключів, state, кешів і залежностей |

Security Group дозволяє TCP 22 для SSH і TCP 3000 для застосунку. Образ AMI за замовчуванням
вибирається з офіційних Amazon Linux 2023 x86_64 у вказаному регіоні; жорстко заданої AMI
з іншого регіону немає. Власну сумісну AMI можна вказати через `ami_id`.

## 1. Підготовка локального комп'ютера

Потрібні Git, Node.js 24, Terraform (перевірено з 1.17.3), AWS CLI v2, OpenSSH.
Для локальної перевірки контейнера також потрібен запущений Docker.
На Windows команди AWS/Terraform можна виконувати в PowerShell, а Bash-скрипти — в WSL або Git Bash.

Terraform: https://developer.hashicorp.com/terraform/install  
AWS CLI: https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html

Клонуй проєкт або онови свій наявний клон:

```bash
git clone https://github.com/lisdanilka-creator/Lysychkin-node-ci.git
cd Lysychkin-node-ci
```

Для вже клонованого репозиторію: `git pull --ff-only origin main`.

Локальна перевірка застосунку:

```bash
npm ci --ignore-scripts
npm run check
npm test
npm run build
npm start
```

Відкрий `http://localhost:3000` та `http://localhost:3000/health`. Для зупинки — Ctrl+C.
При локальному запуску без змінної `APP_REVISION` значення `revision` дорівнює `local`.

## 2. Доступ AWS і Key Pair

Налаштуй AWS CLI **на власному комп'ютері** через `aws configure sso` та `aws sso login`
або через `aws configure`, якщо використовуєш IAM access keys. Не додавай значення ключів у Git.
Перевір активний обліковий запис:

```bash
aws sts get-caller-identity
terraform -v
```

В AWS Console обери регіон `us-east-1` (або зміни його і в Terraform). У
**EC2 → Network & Security → Key Pairs → Create key pair** створи ключ
з назвою **`practice12-key`**, формат приватного ключа — `.pem`.
Збережи завантажений `practice12-key.pem` у локальній папці `terraform`.
Якщо ключ уже є, вкажи його точну назву в `key_name` і шлях до відповідного приватного ключа в локальному `terraform.auto.tfvars`.

`key_name` — назва Key Pair у AWS, **без** `.pem` і шляху. Ключ має існувати
в тому самому регіоні, де Terraform створюватиме інстанс. `private_key_path`
використовується лише в підказці SSH; Terraform не читає і не завантажує приватний ключ.

Потрібні права на опис AMI/AZ і створення, перегляд та видалення EC2, VPC, підмережі,
маршрутів, Internet Gateway і Security Group. Використовуй наданий навчальний IAM-доступ.

## 3. Налаштування Terraform

```bash
cd terraform
```

У Git збережено `terraform.tfvars` з базовими значеннями без секретів.
Для власного регіону й Key Pair створи локальний файл перевизначень:

```bash
cp terraform.tfvars.example terraform.auto.tfvars
```

У PowerShell замість `cp` можна використати `Copy-Item`.
Перевір у `terraform.auto.tfvars` значення `aws_region`, `key_name` та `private_key_path`.
Файли `*.auto.tfvars` виключено з Git. Terraform автоматично завантажить локальні
перевизначення після базового `terraform.tfvars`.
`ami_id = null` означає автоматичний пошук Amazon Linux 2023 x86_64.

За замовчуванням SSH доступний з `0.0.0.0/0`, щоб працювали стандартні GitHub-hosted runners
зі змінними вихідними адресами. Для обмеження SSH задавай `ssh_cidrs` із мережами,
з яких підключатимуться і твій комп'ютер, і runner. Значення лише з твоїм IP заблокує runner.
Для постійного обмеження доречний runner зі сталою IP-адресою.

## 4. Створення EC2

У папці `terraform` виконай:

```bash
terraform init
terraform fmt -check -recursive
terraform validate
terraform plan
terraform apply
```

Переглянь план і підтвердь `apply` словом `yes`. Ці команди створюють реальні платні ресурси:
витрати можуть включати EC2, EBS, публічну IPv4-адресу та трафік залежно від твого тарифу AWS.
Проєкт не створює NAT Gateway або Elastic IP.

Отримай вихідні значення:

```bash
terraform output
terraform output -raw instance_ip
terraform output -raw app_url
```

`instance_ip` — справжня адреса для секрету `EC2_HOST`. Підготовка Docker через cloud-init
триває після `apply`; скрипт деплою чекатиме її завершення. До запуску workflow застосунок
на порту 3000 ще не працюватиме.

Локальний `terraform.tfstate` зберігає зв'язок конфігурації з ресурсами AWS.
Не видаляй і не коміть його: він потрібен для наступних змін і `destroy`.
Оновлення `user_data.sh` спричиняє заміну інстансу; після цього потрібно оновити IP та host key.

## 5. Підтвердження SSH host key

Потрібен не лише приватний ключ користувача, а й перевірений публічний host key сервера.
Після створення інстансу в папці `terraform`:

Git Bash / Linux / WSL:

```bash
chmod 600 practice12-key.pem
EC2_ADDRESS=$(terraform output -raw instance_ip)
ssh-keyscan -t ed25519 "$EC2_ADDRESS" > ec2_known_hosts
ssh-keygen -lf ec2_known_hosts
```

PowerShell:

```powershell
$Ec2Address = terraform output -raw instance_ip
ssh-keyscan -t ed25519 $Ec2Address | Out-File -Encoding ascii ec2_known_hosts
ssh-keygen -lf ec2_known_hosts
```

Порівняй отриманий fingerprint із host key інстансу в
**EC2 → Instances → обраний інстанс → Actions → Monitor and troubleshoot → Get system log**,
секція `SSH HOST KEY FINGERPRINTS`. Це fingerprint сервера, а не fingerprint EC2 Key Pair.
Якщо початковий журнал ще недоступний, зачекай завершення першого завантаження.
Лише після збігу використай вміст `ec2_known_hosts` як секрет `EC2_KNOWN_HOSTS`.
`ssh-keyscan` самостійно не підтверджує, що сервер справжній.

## 6. Секрети GitHub Actions

Відкрий свій репозиторій → **Settings → Secrets and variables → Actions → New repository secret**.

| Назва | Що вказати |
| --- | --- |
| `EC2_HOST` | IP з `terraform output -raw instance_ip`, без `http://` та без `:3000` |
| `EC2_SSH_KEY` | Увесь вміст відповідного приватного `.pem` ключа, з BEGIN/END і переносами рядків |
| `EC2_KNOWN_HOSTS` | Перевірений рядок із `ec2_known_hosts`: IP, тип ключа, публічний ключ |
| `EC2_USER` | Необов'язково; за замовчуванням `ec2-user` для Amazon Linux 2023 |

`GITHUB_TOKEN` GitHub створює автоматично для кожного job; вручну його додавати не потрібно.
Job `image` має `packages: write`, а `deploy` — `packages: read`.
Образ завантажується до **GitHub Container Registry (GHCR)**, тому Docker Hub і окремий
довгостроковий токен реєстру не потрібні. Короткочасний токен workflow передається на EC2
через stdin SSH, а тимчасовий Docker config видаляється після деплою.

## 7. Публікація коду і запуск workflow

Повернись до кореня репозиторію. Перед додаванням коду перевір, що `.pem`,
`.terraform` і state ігноруються:

```bash
cd ..
git check-ignore terraform/practice12-key.pem terraform/.terraform terraform/terraform.tfstate terraform/terraform.auto.tfvars
git status --short
git add .
git diff --cached --name-only
git commit -m "Add Terraform EC2 infrastructure and Docker deployment"
git push origin main
```

Серед підготовлених до коміту файлів не повинно бути приватних ключів,
`terraform.tfstate`, `.terraform/` або `terraform.auto.tfvars`. Файли
`terraform.tfvars`, `terraform.tfvars.example` і `.terraform.lock.hcl`, навпаки, мають бути в Git.

Кожний push у `main` запускає `Practice 12 - Terraform, Docker and EC2`:

1. `verify`: перевірки JS, тести HTTP, тести логіки відновлення контейнера,
   збірка сторінки, синтаксис Bash, `terraform fmt`, `init`, `validate`, `test`.
2. `image`: збірка Docker з SHA коміту, справжня HTTP-перевірка контейнера на runner;
   для `main` — push і контрольний pull із GHCR. Назва образу переводиться в нижній регістр.
3. `deployment_config`: перевірка наявності `EC2_HOST`, `EC2_SSH_KEY`, `EC2_KNOWN_HOSTS`.
   Якщо чогось бракує, job записує **EC2 deployment pending** і перелік відсутніх налаштувань.
4. `deploy`: за наявності секретів і лише для `main` — перевірка SSH host key,
   очікування cloud-init, pull образу за незмінним SHA-256 digest, запуск на порту 3000,
   health check і перевірка SHA коміту.

Якщо новий контейнер не запускається або не проходить перевірку, скрипт намагається
відновити попередній. Перемикання одного EC2 з одним портом передбачає коротку перерву.
Завантаження образу відбувається до зупинки попереднього контейнера.

На pull request і гілках `codex/practice12-*` виконуються перевірки, зокрема Docker smoke test.
Публікація образу і деплой доступні лише для `main`.
Повторний ручний запуск: **Actions → Practice 12 - Terraform, Docker and EC2 → Run workflow → main**.
Якщо конфігурація EC2 неповна, `deploy` буде позначено **skipped**, а в Summary буде
вказано, що реальний деплой не виконано.
GitHub Actions у цьому проєкті не виконує `terraform apply`: інфраструктура створюється
локально за методикою завдання, а AWS credentials не передаються в GitHub.

## 8. Перевірка і здача

Після успішного workflow відкрий URL із `terraform output -raw app_url`.
Перевір `/health`: `status` має дорівнювати `ok`, а `revision` — SHA опублікованого коміту.
Останній job також додає URL та SHA у свій GitHub Actions Summary.

Для підтвердження виконання збережи справжні результати:

- `terraform -v`, `terraform plan` і `terraform apply` з `instance_ip`;
- EC2 та Security Group з портами 22 і 3000;
- успішні jobs `verify`, `image`, `deploy` у GitHub Actions;
- сторінку застосунку і JSON `/health` у браузері;
- після перевірки — `terraform destroy` та відсутність створених ресурсів у AWS.

У поле відповіді на навчальній платформі надішли:

```text
https://github.com/lisdanilka-creator/Lysychkin-node-ci
```

Перед здачею перевір публічний доступ і наявність нових файлів у `main`.
Посилання має відкривати опубліковані файли у `main` та актуальні запуски Actions.

## 9. Видалення інфраструктури після перевірки

З того самого комп'ютера, із тим самим локальним `terraform.tfstate`:

```bash
cd terraform
terraform plan -destroy
terraform destroy
terraform state list
```

Підтвердь `destroy` словом `yes`. Після успіху список state повинен бути порожнім.
У AWS Console перевір, що EC2 завершено, а створені Security Group, підмережу, маршрути,
Internet Gateway і VPC видалено. Наявний Key Pair Terraform не видаляє, бо не створював його.
Не запускай нові push/деплої після видалення сервера, доки не створиш інфраструктуру знову
та не оновиш секрети. Образи GHCR залишаються окремими артефактами в GitHub Packages.

## Типові помилки

| Повідомлення / ознака | Дія |
| --- | --- |
| `InvalidKeyPair.NotFound` | Зістав назву Key Pair і регіон із `terraform.auto.tfvars` |
| `No valid credential sources found` | Налаштуй AWS CLI / SSO на локальному комп'ютері |
| `UnauthorizedOperation` | Перевір дозволи навчального IAM-користувача |
| SSH timeout | Перевір IP, стан EC2, порт 22, `ssh_cidrs` і маршрут до Internet Gateway |
| `Host key verification failed` | Знову перевір host fingerprint і онови `EC2_KNOWN_HOSTS` для нового IP |
| `Permission denied (publickey)` | Перевір відповідність `.pem` до `key_name`, повний вміст секрету, користувача `ec2-user` |
| GHCR `permission_denied` | Перевір `packages: write/read` та доступ репозиторію до відповідного пакета GHCR |
| Docker не готовий | Переглянь `/var/log/practice12-bootstrap.log` та `/var/log/cloud-init-output.log` на EC2 |
| `/health` показує старий SHA | Перевір завершення останнього job `deploy` і його помилки / відновлення контейнера |

## Офіційні джерела

- Terraform install: https://developer.hashicorp.com/terraform/install
- Terraform AWS provider: https://registry.terraform.io/providers/hashicorp/aws/latest/docs
- Terraform mock tests: https://developer.hashicorp.com/terraform/language/tests/mocking
- Docker on AL2023: https://docs.aws.amazon.com/AmazonECS/latest/developerguide/create-container-image.html
- GitHub container publishing: https://docs.github.com/en/actions/tutorials/publish-packages/publish-docker-images
- GHCR authentication: https://docs.github.com/en/packages/working-with-a-github-packages-registry/working-with-the-container-registry
