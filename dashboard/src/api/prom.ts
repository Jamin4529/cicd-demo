// 封装 Prometheus 查询：instant 查当前值，range 查时间序列
// 路径走相对 /prometheus/——生产环境由宿主机 nginx 反代到 9090
export async function instantQuery(query: string) {
  const r = await fetch(`/prometheus/api/v1/query?query=${encodeURIComponent(query)}`)
  return (await r.json()).data.result
}
export async function rangeQuery(query: string, hours = 24, step = '1h') {
  const end = Math.floor(Date.now() / 1000)
  const start = end - hours * 3600
  const r = await fetch(`/prometheus/api/v1/query_range?query=${encodeURIComponent(query)}&start=${start}&end=${end}&step=${step}`)
  return (await r.json()).data.result
}
