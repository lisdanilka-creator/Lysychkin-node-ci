# Початок роботи

Повна інструкція — у [README.md](README.md).

1. Клонуй репозиторій або виконай `git pull --ff-only origin main` у своєму клоні.
2. Перевір застосунок: `npm ci`, `npm test`, `npm run build`, `npm start`.
3. Налаштуй AWS CLI і створи EC2 Key Pair у своєму регіоні.
4. У `terraform` скопіюй `terraform.tfvars.example` у локальний `terraform.auto.tfvars` і вкажи власні параметри.
5. Виконай `terraform init`, `terraform validate`, `terraform plan`, `terraform apply`.
6. Додай `EC2_HOST`, `EC2_SSH_KEY`, `EC2_KNOWN_HOSTS` у GitHub Actions за README.
7. Запусти workflow для `main` і перевір справжній job деплою та сторінку EC2.
8. Надішли викладачеві посилання на репозиторій. Після перевірки виконай `terraform destroy`.

Успішні CI та mock-тести не замінюють запуск реального EC2. Якщо у workflow job
деплою має стан skipped, цей етап ще не виконано; точна причина в job configuration.
Приватний SSH-ключ, AWS credentials і Terraform state не додавай у Git або в чат.
