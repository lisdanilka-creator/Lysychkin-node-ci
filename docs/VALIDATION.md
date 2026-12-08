# Перевірка практичного заняття 12

Актуальні результати виконання зберігаються у [GitHub Actions](https://github.com/lisdanilka-creator/Lysychkin-node-ci/actions/workflows/ci.yml).

| Job | Що підтверджує |
| --- | --- |
| Test application and Terraform | Синтаксис JS/Bash, 6 HTTP-тестів, 7 тестів логіки деплою, збірка сторінки, Terraform fmt/init/validate/mock test |
| Build and test Docker image | Справжня збірка контейнера, HTTP smoke test і відповідність SHA коміту; у main також push/pull GHCR |
| Check EC2 deployment configuration | Наявність назв обов'язкових секретів без розкриття значень; відсутні налаштування перелічено в Summary |
| Deploy to the Terraform EC2 instance | Лише за наявності конфігурації: SSH, завантаження образу, запуск контейнера, health check, перевірка SHA |

## Межі результатів

HTTP-тести запускають справжній локальний Node.js-сервер. Тести `deploy_test.py` використовують
підставну команду Docker для перевірки першого запуску, оновлення, збою pull, збою start,
unhealthy-контейнера та відновлення попередньої версії. Реальну збірку й запуск Docker
перевіряє окремий job image.

Terraform mock test перевіряє план із підставним AWS provider без облікового запису AWS:
публічну IPv4-адресу, Key Pair, порти 22/3000, шифрування диска, IMDSv2 і заміну EC2
при зміні bootstrap. Підставні ID в тесті — лише тестові дані.

Успішна перевірка Terraform не означає, що `terraform apply` вже створив EC2.
Стан **skipped** у job деплою означає, що реальний деплой не виконано.
Потрібні фактичний `apply`, конфігурація EC2 Secrets, успішний job deploy та перевірка
URL сервера, перш ніж позначати всю практичну роботу завершеною.

У цій робочій сесії створення або видалення платних AWS-ресурсів автоматично не виконується.
Кроки реального запуску й `terraform destroy` описано в README.
