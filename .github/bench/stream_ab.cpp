#if defined(_WIN32)
#define NOMINMAX
#include <windows.h>
#else
#include <sys/resource.h>
#endif
#include "scnet/scnet_stream.h"
#ifndef SCNET_MODEL_ONLY
#include "srf_stream.h"
#endif
#include <algorithm>
#include <array>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <memory>
#include <stdexcept>
#include <string>
#include <thread>
#include <vector>
using Clock=std::chrono::steady_clock;
constexpr int rate=48000;
constexpr int channels=8;
static double cpu_seconds(){
#ifdef _WIN32
    FILETIME creation{},exit{},kernel{},user{};
    if(!GetProcessTimes(GetCurrentProcess(),&creation,&exit,&kernel,&user)) throw std::runtime_error("GetProcessTimes");
    auto raw=[](FILETIME t){return (uint64_t(t.dwHighDateTime)<<32)|t.dwLowDateTime;};
    return double(raw(kernel)+raw(user))*1.e-7;
#else
    rusage r{};
    if(getrusage(RUSAGE_SELF,&r)) throw std::runtime_error("getrusage");
    return double(r.ru_utime.tv_sec+r.ru_stime.tv_sec)+(r.ru_utime.tv_usec+r.ru_stime.tv_usec)*1e-6;
#endif
}
struct Audio {
    std::vector<float> in,out;
    int frames;
    explicit Audio(const char* file){
        std::ifstream f(file,std::ios::binary|std::ios::ate);
        if(!f||f.tellg()!=15*rate*2*sizeof(float)) throw std::runtime_error("expected 15 seconds stereo");
        frames=int(f.tellg())/8; in.resize(2*frames);out.resize(channels*frames);
        f.seekg(0); f.read(reinterpret_cast<char*>(in.data()),in.size()*4);
        if(!f) throw std::runtime_error("input read failed");
    }
    void write(const char* file) const{
        if(std::string(file)=="-") return;
        std::ofstream f(file,std::ios::binary);
        f.write(reinterpret_cast<const char*>(out.data()),out.size()*4);
        if(!f) throw std::runtime_error("output write failed");
    }
    void copy(const float* planar,int n,int offset){
        int start=std::max(0,-offset), end=std::min(n,frames-offset);
        if(end<=start)return;
        for(int c=0;c<channels;c++)std::copy_n(planar+c*n+start,end-start,out.data()+c*frames+offset+start);
    }
};
static void offline(const char* model,Audio& a){
    std::string error;
    auto stream=srf::scnet::ScnetEngine::open(model,error);
    if(!stream)throw std::runtime_error(error);
    const int chunk=1024,burst=4096;
    std::vector<float> out(channels*burst);int rendered=0;
    auto drain=[&](){while(int n=stream->read(out.data(),burst)){a.copy(out.data(),n,rendered);rendered+=n;}};
    auto start=Clock::now();double cpu=0,cpu_total=0,wall=0;int begin=0,measured=0;
    std::vector<double> pass_ms;
    for(int pos=0;pos<a.frames;){
        int n=std::min(chunk,a.frames-pos);
        auto before=stream->steps();double ms=stream->step_ms_total();
        stream->push(a.in.data()+pos,a.in.data()+a.frames+pos,n);drain();
        pos+=n;
        if(stream->steps()==before)continue;
        if(stream->steps()==4){begin=pos;cpu=cpu_seconds();start=Clock::now();}
        if(stream->steps()>4 && stream->steps()<=19)pass_ms.push_back(stream->step_ms_total()-ms);
        if(stream->steps()==19){
            cpu_total=cpu_seconds()-cpu;wall=std::chrono::duration<double>(Clock::now()-start).count();measured=pos-begin;
        }
    }
    stream->flush();drain();
    if(rendered<a.frames || pass_ms.size()!=15 || measured<=0)throw std::runtime_error("incomplete render");
    printf("RESULT {\"mode\":\"offline\",\"cores\":%u,\"cpu_s\":%.7f,\"wall_s\":%.7f,\"frames\":%d,\"render_frames\":%d,\"step_ms\":%.6f,\"engine_delay_frames\":%lld,\"pass_ms\":[",
        std::thread::hardware_concurrency(),cpu_total,wall,measured,a.frames,stream->step_audio_ms(),stream->latency_host_samples());
    for(size_t i=0;i<pass_ms.size();++i)printf("%s%.4f",i?",":"",pass_ms[i]);
    printf("]}\n");
}
#ifndef SCNET_MODEL_ONLY
static void live(const char* model,Audio& a,int requested_delay_ms,double clock_scale){
    char err[256]{};
    std::unique_ptr<srf_stream,decltype(&srf_stream_close)> s(srf_stream_open_scnet(model,requested_delay_ms,err,sizeof(err)),srf_stream_close);
    if(!s)throw std::runtime_error(err);
    int delay=srf_stream_delay_samples(s.get());
    int total=a.frames+delay;
    constexpr int block=256;
    std::array<float,block> silence{};std::array<float,block*channels> out{};
    auto begin=Clock::now(),start=begin;double c0=cpu_seconds(),cpu=0,wall=0;
    long long steps0=0,steps1=0;
    for(int pos=0;pos<total;){
        bool music=pos<a.frames;
        int n=std::min(block,(music?a.frames:total)-pos);
        const float* l=music?a.in.data()+pos:silence.data();
        const float* r=music?a.in.data()+a.frames+pos:silence.data();
        if(srf_stream_process(s.get(),l,r,n,out.data())!=0)throw std::runtime_error("audio callback");
        a.copy(out.data(),n,pos-delay);
        int prev=pos;pos+=n;
        std::this_thread::sleep_until(begin+std::chrono::duration_cast<Clock::duration>(std::chrono::duration<double>(clock_scale*pos/rate)));
        if(prev<3*rate && pos>=3*rate){start=Clock::now();c0=cpu_seconds();steps0=srf_stream_steps(s.get());}
        if(pos==a.frames){cpu=cpu_seconds()-c0;wall=std::chrono::duration<double>(Clock::now()-start).count();steps1=srf_stream_steps(s.get());}
    }
    const long long accepted=srf_stream_in_samples(s.get()), rendered=srf_stream_out_samples(s.get());
    if(accepted<0 || accepted>total || rendered!=total) throw std::runtime_error("invalid callback frame counters");
    printf("RESULT {\"mode\":\"live\",\"cores\":%u,\"cpu_s\":%.7f,\"wall_s\":%.7f,\"delay_frames\":%d,\"input_dropped_frames\":%lld,\"starved_frames\":%lld,\"step_ms\":%.5f,\"p95_ms\":%.3f,\"measured_steps\":%lld}\n",
        std::thread::hardware_concurrency(),cpu,wall,delay,total-accepted,srf_stream_starved(s.get()),srf_stream_step_audio_ms(s.get()),srf_stream_step_ms_p95(s.get()),steps1-steps0);
}
#endif
int main(int argc,char**argv) try {
    if(argc<5)return 2;
    Audio a(argv[2]);
    if(std::string(argv[3])=="offline")offline(argv[1],a);
#ifndef SCNET_MODEL_ONLY
    else live(argv[1],a,argc>5?std::atoi(argv[5]):0,argc>6?std::atof(argv[6]):1.0);
#else
    else return 2;
#endif
    a.write(argv[4]);
} catch(const std::exception& error) {
    fprintf(stderr,"%s\n",error.what());
    return 1;
}
