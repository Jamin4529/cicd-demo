import { defineConfig } from 'vite'
import vue from '@vitejs/plugin-vue'

// base 必须与宿主机 nginx 的 /dashboard/ 前缀配对：
// 打包产物引用 /dashboard/assets/...，nginx 剥前缀转发给容器 /assets/...
export default defineConfig({
  base: '/dashboard/',
  plugins: [vue()],
})
