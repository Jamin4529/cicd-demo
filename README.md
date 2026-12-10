# CI/CD 自动交付与可观测性流水线

基于 Jenkins + Docker + k3s 的全自动交付流水线：代码 push 后无人值守完成构建、镜像推送、滚动更新，并配备指标监控与钉钉自动告警。

## 功能一览

| 能力 | 实现 |
|---|---|
| 自动交付 | Gitee Webhook → Jenkins Pipeline → 变更检测 → 条件构建 → ACR → kubectl 滚动更新 |
| 一键回滚 | `git revert` 即自动恢复上一版本 |
| 统一入口 | 宿主机 Nginx 按路径分发业务 / 看板 / Grafana / Prometheus 四类服务 |
| 实时看板 | Vue + ECharts，构建成功率与部署次数 30 秒自刷新 |
| 自动告警 | Pod 异常 / 副本缺失 / 构建失败 / Jenkins 存活四类规则 → Alertmanager → 钉钉机器人 |
| 失败通知 | 构建失败秒级推送钉钉（不走告警链路，直发） |

## 架构

```
笔记本 push ──> Gitee ──Webhook──> Jenkins(容器)
                                    │ 变更检测(diff)→条件构建
                                    │ Docker BuildKit 构建镜像
                                    │ 推送 ACR 私有仓库
                                    ▼ kubectl set image
                        k3s 集群(prod 命名空间)
                        ├─ app        Deployment ── NodePort 30080
                        └─ dashboard  Deployment ── NodePort 30081
                                             ▲
宿主机 Nginx :80 ────────────────────────────┘ 统一入口(路径分发)
Prometheus(容器) ──抓取──> Jenkins + kube-state-metrics
      └─ rules.yml ──> Alertmanager ──> webhook-dingtalk ──> 钉钉群
```

## 快速复现

分阶段实操手册见 **`docs/项目实施手册.md`**（每步带验证点，附录 A~E 为各阶段踩坑复盘），核心流程：

```bash
# 1. 基础环境：Docker + k3s(--disable traefik) + Jenkins 容器 + kube-state-metrics
# 2. CI：Gitee 建仓、Vite 应用、Dockerfile 多阶段构建、Jenkinsfile 流水线
# 3. CD：kustomize 部署清单 + set image 滚动更新 + Webhook 自动触发
# 4. 监控：Prometheus/Grafana 容器化，抓取 Jenkins 与集群指标
# 5. 入口：Nginx 统一分发（注意删除 Ubuntu 默认站点）
# 6. 看板：Vue + ECharts，vite base 与 nginx 前缀剥离成对配置
# 7. 告警：rules.yml 分级规则 + Alertmanager + 钉钉适配器
```

## 技术选型

| 层 | 选型 | 理由 |
|---|---|---|
| 代码仓库 | Gitee | Webhook 原生触发；路径过滤不支持，判断放 Jenkinsfile |
| CI/CD | Jenkins 声明式 Pipeline | 裸 Docker 跑省内存；插件生态成熟（GWT/Prometheus/钉钉） |
| 镜像仓库 | 阿里云 ACR 个人版 | 免费；集群内走 VPC 地址免流量费 |
| 集群 | k3s（ECS 单节点） | 轻量 K8s 发行版，资源占用适合 2C8G |
| 部署 | Kustomize + kubectl | 无模板引擎负担，diff 友好 |
| 包管理 | pnpm | 依赖安装比 npm 快 3~5 倍 |
| 镜像构建 | BuildKit + cache mount | 层缓存加速重复构建 |
| 监控 | Prometheus + kube-state-metrics + Alertmanager | 15 天保留期；KSM 需手动 apply（k3s 不自带） |
| 看板 | Vue3 + ECharts（自绘）+ Grafana（Jenkins 内置大盘） | Vue 直查 Prometheus API，展示逻辑可控 |

## 关键设计

- **变更检测**：`git diff HEAD~1` 按目录判定构建目标，改哪个构建哪个，避免全量构建
- **凭据管理**：镜像仓库密码、Git 凭据全部存 Jenkins Credentials，仓库内零密钥
- **SPA 子路径**：vite `base` 与 nginx `proxy_pass` 尾斜杠必须成对配置，缺一白屏
- **告警格式**：规则 summary 统一前缀，适配钉钉机器人关键词过滤

## 实测数据

- push → 公网更新：约 1 分钟（构建 ~30s + 滚动更新 ~30s）
- 故障注入 → 告警触达：约 2.5 分钟（for 2m + group_wait 30s）
- 构建失败 → 钉钉通知：秒级
- 踩坑复盘：17 项（MTU/PMTUD 黑洞、企微 60020 通道判别、告警关键词过滤、SPA 双配对等）

## Roadmap

- [ ] Loki 日志链路（Promtail → Loki，日志告警）
- [ ] blackbox-exporter 外部探测
- [ ] SLO 错误预算 + 双窗口燃烧率告警
- [ ] GitOps（Argo CD，声明式拉取部署）

## License

MIT
