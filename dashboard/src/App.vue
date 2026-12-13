<script setup lang="ts">
import { ref, onMounted } from 'vue'
import * as echarts from 'echarts'
import { instantQuery, rangeQuery } from './api/prom'

const successRate = ref('--')
const deployCount = ref('--')

async function loadCards() {
  const sr = await instantQuery('sum(increase(default_jenkins_builds_success_build_count_total[6h])) / (sum(increase(default_jenkins_builds_success_build_count_total[6h])) + sum(increase(default_jenkins_builds_failed_build_count[6h]))) * 100')
  successRate.value = sr[0]?.value[1] ?? '--'
  const dc = await instantQuery('sum(increase(default_jenkins_builds_success_build_count_total[24h]))')
  deployCount.value = dc[0]?.value[1] ?? '0'
}

async function loadTrend() {
  const data = await rangeQuery('sum(increase(default_jenkins_builds_success_build_count_total[1d]))', 168, '24h')
  const chart = echarts.init(document.getElementById('trend')!)
  chart.setOption({
    xAxis: { type: 'category', data: data[0]?.values.map((v: any) => new Date(v[0] * 1000).toLocaleDateString()) ?? [] },
    yAxis: { type: 'value', minInterval: 1 },
    series: [{ type: 'bar', data: data[0]?.values.map((v: any) => Number(v[1])) ?? [] }],
  })
}

onMounted(() => { loadCards(); loadTrend(); setInterval(loadCards, 30000) })
</script>

<template>
  <div style="max-width: 960px; margin: 0 auto; padding: 24px">
    <h2>CI/CD 看板</h2>
    <div style="display: flex; gap: 16px">
      <div>构建成功率: {{ successRate }}%</div>
      <div>24h 构建次数: {{ deployCount }}</div>
    </div>
    <div id="trend" style="width: 100%; height: 320px; margin-top: 24px"></div>
  </div>
</template>
Tue Dec  8 11:55:41     2026
