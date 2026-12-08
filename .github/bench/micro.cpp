#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <random>
#include <vector>
#include <cblas.h>
#include <immintrin.h>
using clk=std::chrono::steady_clock;

template<int R, int V>
inline void panel(const float* a,int lda,const float* w,float* c,int ldc,int K){
    __m256 acc[R][V];
    for (int i=0;i<R;i++) for (int j=0;j<V;j++) acc[i][j]=_mm256_setzero_ps();
    for (int k=0;k<K;k++){
        __m256 b[V];
        for(int j=0;j<V;j++) b[j]=_mm256_loadu_ps(w+8*(k*V+j));
        for (int i=0;i<R;i++){
            __m256 v=_mm256_broadcast_ss(a+i*lda+k);
            for (int j=0;j<V;j++) acc[i][j]=_mm256_fmadd_ps(v,b[j],acc[i][j]);
        }
    }
    for (int i=0;i<R;i++)for(int j=0;j<V;j++)_mm256_storeu_ps(c+ldc*i+j*8,acc[i][j]);
}
template<int R,int V,bool unfold=false>
inline void tails(int nr,const float* a,int lda,const float* b,float* c,int ldc,int k) {
    if (nr==R) return panel<R,V>(a,lda,b,c,ldc,k);
    if constexpr(R>1) tails<R-1,V>(nr,a,lda,b,c,ldc,k);
}
template<int R,int V,bool Nfirst>
void calc(const float* a,int lda,const float* b,float*c,int m,int n,int k){
    constexpr int N=V*8;
    if constexpr(Nfirst){
        for(int j=0;j<n;j+=N)for(int i=0;i<m;i+=R)
            tails<R,V>(std::min(R,m-i),a+i*lda,lda,b+j*k,c+i*n+j,n,k);
    }else{
        for(int i=0;i<m;i+=R)for(int j=0;j<n;j+=N)
            tails<R,V>(std::min(R,m-i),a+i*lda,lda,b+j*k,c+i*n+j,n,k);
    }
}
void pack(std::vector<float>& o,const std::vector<float>& trans,int n,int k,int w) {
    for(int j=0;j<n;j+=w) for(int t=0;t<k;t++)for(int q=0;q<w;q++)
        o[j*k+t*w+q]=trans[(j+q)*k+t];
}
static void trial(int m,int k){
    int n=4*k;
    std::vector<float>a(2*m*k),trans(n*k),b(k*n),p16(k*n),p32(k*n),c(m*n),ref(m*n);
    std::mt19937 rand(4312);
    for(auto& r:a) r=(int(rand()%2001)-1000)/1024.f;
    for(auto& r:trans) r=(int(rand()%2001)-1000)/1024.f;
    for(int i=0;i<k;i++)for(int j=0;j<n;j++)b[i*n+j]=trans[j*k+i];
    pack(p16,trans,n,k,16);pack(p32,trans,n,k,32);
    auto base=[&]{cblas_sgemm(CblasRowMajor,CblasNoTrans,CblasNoTrans,m,n,k,1,a.data(),2*k,b.data(),n,0,c.data(),n);};
    base();ref=c;
    auto bench=[&](const char* name,auto f){
        f(); float err=0;
        for(size_t i=0;i<c.size();i++)err=std::max(err,std::fabs(c[i]-ref[i]));
        if(err>0.001f){printf("error %f\n",err);std::exit(1);}
        int loops=std::max(3, int(1.2e8/(m*n*k))); std::vector<double> ms;
        for(int run=0;run<4;run++){
            auto st=clk::now();for(int i=0;i<loops;i++)f();
            ms.push_back(std::chrono::duration<double,std::micro>(clk::now()-st).count()/loops);
        }
        std::sort(ms.begin(),ms.end());printf("MICRO %d %d %-13s %.3f\n",m,k,name,ms[1]);
    };
    bench("blas_nn",base);
    bench("blas_nt",[&]{cblas_sgemm(CblasRowMajor,CblasNoTrans,CblasTrans,m,n,k,1,a.data(),2*k,trans.data(),k,0,c.data(),n);});
#define RUN(R,V,F,P,L) bench(L,[&]{calc<R,V,F>(a.data(),2*k,P.data(),c.data(),m,n,k);})
    RUN(6,2,true,p16,"6x16_n"); RUN(6,2,false,p16,"6x16_m");
    RUN(4,2,true,p16,"4x16_n"); RUN(4,2,false,p16,"4x16_m");
    RUN(3,4,true,p32,"3x32_n"); RUN(3,4,false,p32,"3x32_m");
#undef RUN
    fflush(stdout);
}
int main(){
    openblas_set_num_threads(1);
    printf("BLAS %s\n",openblas_get_config());
    for(int h:{128,256})for(int m:{14,20,41,57,80})trial(m,h);
}
