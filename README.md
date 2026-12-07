<div align="center">

# 📰 News App

**A news app built with Flutter and BLoC that shows the latest headlines by category.**

Read top stories in Business, Sports, Health, and Science, search any topic, and open full articles without leaving the app.

![Flutter](https://img.shields.io/badge/Flutter-02569B?style=for-the-badge&logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-0175C2?style=for-the-badge&logo=dart&logoColor=white)
![BLoC](https://img.shields.io/badge/State-BLoC%20%2F%20Cubit-7B61FF?style=for-the-badge)
![NewsAPI](https://img.shields.io/badge/API-NewsAPI-E34F26?style=for-the-badge)

</div>

---

## 📸 Screenshots

| Business | Sports | Science | Search | Dark Mode |
|:---:|:---:|:---:|:---:|:---:|
| <img src="docs/screenshots/business.png" width="170"/> | <img src="docs/screenshots/sports.png" width="170"/> | <img src="docs/screenshots/science.png" width="170"/> | <img src="docs/screenshots/search.png" width="170"/> | <img src="docs/screenshots/dark_business.png" width="170"/> |

> Screenshots are taken automatically from the web build — see [Updating the screenshots](#-updating-the-screenshots).

---

## ✨ Features

- 📂 **4 news categories** — Business, Sports, Health, and Science, each managed by its own Cubit
- 🔍 **Search** for any news topic
- 🌐 **Read full articles in-app** using WebView
- 🌙 **Dark / Light mode**, saved with Shared Preferences
- ⚠️ Friendly **error screens** when the request fails
- 🐞 Custom **BLoC observer** for easier debugging

---

## 🛠️ Tech Stack

| Category | Tools |
|---|---|
| Framework | Flutter, Dart |
| State Management | BLoC / Cubit (`flutter_bloc`) |
| Networking | Dio + [NewsAPI](https://newsapi.org/) |
| Architecture | Repository pattern |
| Dependency Injection | GetIt |
| Error Handling | Dartz (`Either`) |
| Navigation | GoRouter |
| Local Storage | Shared Preferences |
| Other | WebView Flutter, HexColor |

---

## 🏗️ Project Structure

```
lib/
├── Core/
│   ├── Api/              # Dio ApiService
│   ├── Cache/            # Shared Preferences helper
│   ├── errors/           # Failure classes
│   ├── Helper/
│   ├── Utils/            # Router, service locator
│   └── Widgets/          # Category list, app bar, error widget…
├── Cubit/
│   ├── App_cubit/        # Theme & navigation
│   ├── News_cubit/       # Business news
│   ├── Sports_cubit/
│   ├── healths_cubit/
│   ├── sciences_cubit/
│   └── Search_cubit/
├── Layout/               # Main layout with bottom navigation
├── Models/               # Article model
├── repo/                 # NewsRepo + implementation
├── Theme/
├── Views/                # Category screens, search, WebView
└── main.dart
tool/
└── screenshots.dart      # Takes the README screenshots
docs/
└── screenshots/          # Generated screenshots
```

---

## 🚀 Getting Started

### Prerequisites
- Flutter SDK **3.7+**
- A free API key from [newsapi.org](https://newsapi.org/register)

### Installation

```bash
# 1. Clone the repository
git clone https://github.com/ali4hassan9ali2022/news.git
cd news

# 2. Install dependencies
flutter pub get

# 3. Add your NewsAPI key in lib/repo/news_repo_impl.dart

# 4. Run the app
flutter run
```

> ℹ️ The free NewsAPI plan only works on `localhost` / debug builds.

---

## 📷 Updating the screenshots

The screenshots above are made by a script that opens the web build in headless Chrome, visits the tabs, runs a search, and saves each screen. Google Chrome must be installed. The news is live, so the pictures change on every run.

```bash
flutter build web --release
dart run tool/screenshots.dart
```

The images are saved to `docs/screenshots/`. The article screen is not included because WebView does not run on the web.

---

## 👨‍💻 Author

**Ali Kasrawy** – Flutter Developer

[![LinkedIn](https://img.shields.io/badge/LinkedIn-0A66C2?style=for-the-badge&logo=linkedin&logoColor=white)](https://www.linkedin.com/in/ali-kasrawy-19bab8294/)
[![GitHub](https://img.shields.io/badge/GitHub-181717?style=for-the-badge&logo=github&logoColor=white)](https://github.com/ali4hassan9ali2022)

⭐ If you like this project, give it a star!
