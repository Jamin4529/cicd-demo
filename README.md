# CI/CD 自动交付、安全左移与 GitOps 可观测平台

基于 **Jenkins + Docker + Trivy + Kustomize + Nginx + k3s + ArgoCD** 的全自动云原生交付平台：代码 `push` 后无人值守完成增量构建、镜像漏洞扫描、90:10 金丝雀灰度与秒级回切、GitOps 声明式同步，并配套 Prometheus + Grafana + Alertmanager + 钉钉告警闭环。

## 功能一览

| 能力 | 实现 |
|---|---|
| 增量触发与多环境 | Gitee Webhook + `git diff` 增量判断；Kustomize `base` + `overlays/(dev \| prod)` 隔离部署与配额差异化 |
| 安全左移（DevSecOps） | 构建后推仓前引入 Trivy 容器化扫描（本地缓存 + 国内漏洞库加速），检出高危 CVE 标 `UNSTABLE` 并钉钉告警 |
| 金丝雀发布与秒级回切 | `app-stable` + `app-canary`（`track` 标签隔离）+ 容器化 Nginx `upstream` 90:10 分流 + `try-catch` 超时自动回切 |
| GitOps 声明式同步 | Jenkins 审批后通过 `GIT_ASKPASS` 写回 `overlays/prod` tag 并主动唤醒 ArgoCD，`selfHeal: true` 防漂移自愈 |
| 统一入口与看板 | 容器化 Nginx 80 端口统一反代业务、Vue3+ECharts 看板、Grafana、Prometheus、Webhook |
| 监控与双通道告警 | Prometheus + KSM + Loki + Promtail 采指标与日志、4 类告警规则经 Alertmanager + `webhook-dingtalk` 推送；构建与安全异常直达钉钉 |

## 架构

```text
笔记本 push ──▶ Gitee ──Webhook──▶ Jenkins (Docker 容器)
                                      ├─ 变更检测 (git diff) + 参数化 (dev / prod)
                                      ├─ Docker BuildKit 多阶段构建 (+ apk upgrade 修复 CVE)
                                      ├─ Trivy 安全扫描 (/opt/trivy-cache 缓存加速)
                                      ├─ 推送阿里云 ACR (VPC 内网端点)
                                      ├─ [dev] kubectl set image 直发 (ClusterIP)
                                      └─ [prod] app-canary 90:10 灰度验证
                                            ├─ 异常/拒绝/超时 ──▶ <1s 回切 100% stable
                                            └─ 确认全量 ──▶ 写回 Git tag ([skip ci]) + refresh=hard
                                                                  │
                                                                  ▼
                                                          ArgoCD (selfHeal)
                                                                  │
                                                                  ▼
                                            k3s 集群 (prod 命名空间)
                                              ├─ app-stable   NodePort 30080
                                              ├─ app-canary   NodePort 30082
                                              └─ dashboard    NodePort 30081

容器化 Nginx (:80) ── upstream(30080/30082) + 路径分发(/, /dashboard/, /grafana/, /prometheus/)
Prometheus (:9090) ──▶ Jenkins + kube-state-metrics ──▶ rules.yml ──▶ Alertmanager ──▶ 钉钉群
```

## 快速复现

完整分阶段实施手册与踩坑复盘见 [`docs/项目实施手册.md`](docs/项目实施手册.md)（含阶段 0～7 及全套实战排障附录）：
1. **基础底座**：Docker + k3s（`--disable traefik`）+ kube-state-metrics + Jenkins 容器
2. **CI 与安全左移**：多阶段构建 + 阿里云源 `apk upgrade` 修 CVE + Trivy 容器化扫描（DaoCloud 源缓存）
3. **多环境与金丝雀**：Kustomize `dev`/`prod` 隔离 + `app-stable`/`app-canary` + `canary-switch.sh`
4. **可观测与统一入口**：Prometheus + Grafana（26040）+ 容器化 Nginx（80）+ Vue3/ECharts 看板
5. **告警与 GitOps**：Alertmanager + 钉钉双通道 + 精简版 ArgoCD（`selfHeal` + `gitops-update.sh`）

## 实测数据

- **CI + Trivy 安全扫描**：双镜像构建约 `13s`，缓存命中后 Trivy 扫描仅 **`1~3s`**；成功拦截 `libcrypto3`/`libssl3`/`libxml2` 高危 CVE（标黄 `UNSTABLE` + 钉钉通知），修复后降至 **0 HIGH / 0 CRITICAL**。
- **金丝雀流量与回切**：注入 `/api/health` 500 故障，100 次请求实测 **`90 次 200 / 10 次 500`**（精准 90:10）；点击 Abort 后回切耗时 **`321 ms`**，随即 30 次请求全部 `200`。
- **ArgoCD GitOps**：缩容 `dex` / `notifications` 后 2C8G 节点可用内存余 **`4.9Gi`**；手工 `scale` 漂移 **15s 内自愈**；端到端 `push → 灰度审批 → 写回 Git → Synced/Healthy` 闭环无循环触发。
- **监控告警链路**：故障注入至钉钉触发约 `2.5 分钟`（`for 2m + group_wait 30s`）；构建失败与安全告警**秒级直达**。

## Roadmap

- [x] Kustomize 多环境（`dev` / `prod` 命名空间与配额隔离）
- [x] Trivy 容器镜像安全扫描（安全左移）
- [x] Nginx 90:10 金丝雀发布与秒级自动回切
- [x] GitOps（ArgoCD 声明式拉取同步与防漂移自愈）
- [x] Loki 日志链路（Promtail + Loki + Ruler v2 5xx 告警）

## License

[MIT](LICENSE)
