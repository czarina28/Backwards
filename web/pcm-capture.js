/* Capture the actual mono input samples without an audio codec or effects. */
class BackwardsPCM extends AudioWorkletProcessor {
  constructor(options) {
    super();
    const seconds=Math.max(1,Math.min(15,options.processorOptions?.seconds||15));
    this.buffer=new Float32Array(Math.ceil(sampleRate*seconds));
    this.length=0;
    this.done=false;
    this.port.onmessage=e=>{if(e.data==='stop')this.finish();};
  }
  finish(){
    if(this.done)return;
    this.done=true;
    const samples=this.buffer.slice(0,this.length);
    this.port.postMessage({type:'pcm',samples},[samples.buffer]);
    this.buffer=null;
  }
  process(inputs){
    if(this.done)return false;
    const data=inputs[0]?.[0];
    if(data?.length){
      const size=Math.min(data.length,this.buffer.length-this.length);
      this.buffer.set(data.subarray(0,size),this.length);this.length+=size;
      if(this.length===this.buffer.length)this.finish();
    }
    // Output remains silent; audio never loops back to the microphone.
    return !this.done;
  }
}
registerProcessor('backwards-pcm',BackwardsPCM);
